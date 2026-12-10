import BreezeKit
import SwiftData
import SwiftUI

/// A workout pushed onto a navigation stack: an earlier workout from today or
/// a workout on a day opened from the calendar.
///
/// An ended workout opens read-only, because looking back is the usual
/// reason to open it. Edit brings up the pad, and Done goes back. A workout
/// or draft that was just started here opens straight to logging.
struct PastWorkoutView: View {
    @State private var session: WorkoutSession
    @State private var isEditing: Bool
    @Environment(\.dismiss) private var dismiss

    init(workout: Workout) {
        self.init(session: WorkoutSession(workout: workout), startsEditing: workout.isLive)
    }

    init(session: WorkoutSession, startsEditing: Bool) {
        _session = State(initialValue: session)
        _isEditing = State(initialValue: startsEditing)
    }

    var body: some View {
        Group {
            if isEditing || session.workout == nil {
                WorkoutScreen(session: session, onDone: { withAnimation(.snappy) { isEditing = false } })
            } else if let workout = session.workout {
                WorkoutOverview(session: session, workout: workout, onEdit: { withAnimation(.snappy) { isEditing = true } })
            }
        }
        .onChange(of: session.isClosed) { if session.isClosed { dismiss() } }
    }
}

/// A read-only look at a workout: every exercise with all of its sets.
struct WorkoutOverview: View {
    let session: WorkoutSession
    let workout: Workout
    let onEdit: () -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.exerciseLibrary) private var library
    @AppStorage(SettingsKey.unit) private var unit = WeightUnit.pounds
    @State private var confirmingDelete = false

    var body: some View {
        List {
            ForEach(workout.orderedEntries) { entry in
                Section {
                    let sets = entry.orderedSets
                    if sets.isEmpty {
                        Text("No sets")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(Array(sets.enumerated()), id: \.element.persistentModelID) { index, set in
                            SetRowLabel(
                                set: set, number: index + 1, unit: unit,
                                step: library.weightStep(for: entry.exerciseID, in: unit),
                                equipment: library.equipment(for: entry.exerciseID))
                        }
                    }
                } header: {
                    Text(library.name(for: entry.exerciseID))
                        .font(.headline)
                        .foregroundStyle(.primary)
                        .textCase(nil)
                }
            }
            if workout.orderedEntries.isEmpty {
                Text("No exercises")
                    .foregroundStyle(.secondary)
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle(workout.displayName)
        .navigationSubtitle(workout.timeSummary)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Edit", action: onEdit)
                    .accessibilityIdentifier("editWorkoutButton")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu("More", systemImage: "ellipsis") {
                    Button("Delete Workout", systemImage: "trash", role: .destructive) { confirmingDelete = true }
                }
            }
        }
        .confirmationDialog("Delete this workout?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Delete Workout", role: .destructive) {
                session.deleteWorkout(using: WorkoutStore(context: context))
            }
        } message: {
            Text("All of its exercises and sets will be deleted.")
        }
    }
}
