import BreezeKit
import SwiftData
import SwiftUI

/// The Today tab: the live workout, or a way to start one.
struct TodayView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(SettingsKey.autoEndInterval) private var autoEndInterval = WorkoutRules.defaultAutoEndInterval
    @State private var dayStart = Calendar.current.startOfDay(for: .now)

    var body: some View {
        TodayContent(dayStart: dayStart)
            .task(id: scenePhase) {
                // Catch midnight and auto-end while the app stays open.
                guard scenePhase == .active else { return }
                repeat {
                    tick()
                } while (try? await Task.sleep(for: .seconds(60))) != nil
            }
    }

    private func tick() {
        let today = Calendar.current.startOfDay(for: .now)
        if today != dayStart { dayStart = today }
        try? WorkoutStore(context: context).endExpiredWorkouts(interval: autoEndInterval)
    }
}

/// Today's content. A new day rebuilds the query but keeps the view's state,
/// so a workout in progress at midnight carries on undisturbed.
private struct TodayContent: View {
    let dayStart: Date

    @Environment(\.modelContext) private var context
    @Query private var workouts: [Workout]
    @State private var session: WorkoutSession?
    @State private var addingExercise = false
    @State private var choosingTemplate = false
    @State private var alert: SessionAlert?

    init(dayStart: Date) {
        self.dayStart = dayStart
        // Today's workouts plus a live one that started before midnight.
        _workouts = Query(filter: #Predicate { $0.startedAt >= dayStart || $0.endedAt == nil }, sort: \.startedAt)
    }

    private var live: Workout? {
        workouts.last(where: \.isLive)
    }

    private var earlier: [Workout] {
        workouts.filter { !$0.isLive && $0.startedAt >= dayStart }
    }

    private var isDayFull: Bool {
        !WorkoutRules.canAddWorkout(toDayWith: workouts.count { $0.startedAt >= dayStart })
    }

    var body: some View {
        NavigationStack {
            Group {
                if let session, !session.isClosed {
                    VStack(spacing: 0) {
                        if !earlier.isEmpty { EarlierWorkoutsBar(workouts: earlier) }
                        WorkoutScreen(session: session)
                    }
                } else if live != nil {
                    // The live workout is adopted on the next update.
                    Color.clear
                } else {
                    TodayEmptyState(
                        earlier: earlier, isDayFull: isDayFull,
                        onStartTemplate: { choosingTemplate = true },
                        onAddMovement: { addingExercise = true })
                }
            }
            .navigationDestination(for: Workout.self) { PastWorkoutView(workout: $0) }
        }
        .sheet(isPresented: $addingExercise) {
            ExercisePicker(suggestions: suggestions, current: []) { id in
                session = WorkoutSession(workout: nil, draftExerciseIDs: [id])
            }
        }
        .sheet(isPresented: $choosingTemplate) {
            StartTemplateSheet { template in
                do {
                    session = WorkoutSession(workout: try WorkoutStore(context: context).startWorkout(from: template))
                } catch WorkoutStoreError.dayFull {
                    alert = .dayFull
                } catch {
                    alert = .saveFailed
                }
            }
        }
        .alert(item: $alert) { alert in
            switch alert {
            case .dayFull: Alert(title: Text("That's four workouts today"))
            case .saveFailed: Alert(title: Text("Couldn't start the workout"), message: Text("Please try again."))
            }
        }
        .onChange(of: live?.persistentModelID, initial: true) { sync() }
        .onChange(of: session?.isClosed) { sync() }
    }

    private var suggestions: [String] {
        let history = (try? WorkoutStore(context: context).recentHistory()) ?? []
        return ExerciseSuggestions.suggest(current: nil, history: history, excluding: [])
    }

    /// Keeps the session in step with the live workout: adopt a live workout,
    /// and drop a session whose workout ended or was deleted. A draft has no
    /// workout yet and stays until it is closed.
    private func sync() {
        if let session, session.isClosed {
            self.session = nil
        }
        if let live {
            if let session {
                session.adopt(live)
            } else {
                session = WorkoutSession(workout: live)
            }
        } else if let workout = session?.workout, workout.modelContext == nil || !workout.isLive {
            session = nil
        }
    }
}

/// Today with no live workout: earlier workouts, then big thumb-zone buttons.
private struct TodayEmptyState: View {
    let earlier: [Workout]
    let isDayFull: Bool
    let onStartTemplate: () -> Void
    let onAddMovement: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            if earlier.isEmpty {
                ContentUnavailableView {
                    Label("Ready when you are", systemImage: "figure.strengthtraining.traditional")
                } description: {
                    Text("Start from a template or add your first movement.")
                }
            } else {
                List {
                    Section("Earlier today") {
                        ForEach(earlier) { workout in
                            NavigationLink(value: workout) { WorkoutSummaryRow(workout: workout) }
                        }
                    }
                }
                .listStyle(.insetGrouped)
            }

            VStack(spacing: 12) {
                if isDayFull {
                    Text("That's \(WorkoutRules.maxWorkoutsPerDay) workouts today, the daily limit. Add to one above.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.bottom, 8)
                } else {
                    Button(action: onStartTemplate) {
                        Label("Start template", systemImage: "list.bullet.rectangle")
                            .font(.title3.weight(.semibold))
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                    .frame(height: 60)
                    .accessibilityIdentifier("startTemplateButton")

                    HStack(spacing: 10) {
                        Button(action: onAddMovement) {
                            Label("Add movement", systemImage: "plus")
                                .font(.title3.weight(.semibold))
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .buttonBorderShape(.capsule)
                        .accessibilityIdentifier("addMovementButton")

                        MicButton()
                            .frame(width: 76)
                    }
                    .frame(height: 60)
                }
            }
            .padding(.horizontal)
            .padding(.bottom, 12)
        }
        // Match the grouped list so the buttons don't sit on a separate band.
        .background(earlier.isEmpty ? Color(.systemBackground) : Color(.systemGroupedBackground))
        .navigationTitle("Today")
    }
}

/// A row of chips for today's earlier workouts above the live one.
private struct EarlierWorkoutsBar: View {
    let workouts: [Workout]

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                Text("Earlier")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                ForEach(workouts) { workout in
                    NavigationLink(value: workout) {
                        HStack(spacing: 6) {
                            Circle().fill(Color.workout(workout)).frame(width: 8, height: 8)
                            Text(workout.displayName)
                            Text(workout.startedAt, format: .dateTime.hour().minute())
                                .foregroundStyle(.secondary)
                        }
                        .font(.caption.weight(.medium))
                        .padding(.horizontal, 10)
                        .frame(height: 28)
                        .background(Capsule().fill(Color(.tertiarySystemFill)))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal)
        }
        .scrollIndicators(.hidden)
        .padding(.vertical, 4)
    }
}

/// Name, color, time and size of a workout.
struct WorkoutSummaryRow: View {
    let workout: Workout

    var body: some View {
        let entries = workout.orderedEntries
        let setCount = workout.allSets.count
        HStack(spacing: 12) {
            Circle()
                .fill(Color.workout(workout))
                .frame(width: 12, height: 12)
            VStack(alignment: .leading, spacing: 2) {
                Text(workout.displayName)
                    .font(.body.weight(.semibold))
                Text("^[\(entries.count) exercise](inflect: true) · ^[\(setCount) set](inflect: true)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text(workout.startedAt, format: .dateTime.hour().minute())
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }
}

/// An earlier workout opened from Today, fully editable.
struct PastWorkoutView: View {
    @State private var session: WorkoutSession
    @Environment(\.dismiss) private var dismiss

    init(workout: Workout) {
        _session = State(initialValue: WorkoutSession(workout: workout))
    }

    var body: some View {
        WorkoutScreen(session: session)
            .onChange(of: session.isClosed) { if session.isClosed { dismiss() } }
    }
}
