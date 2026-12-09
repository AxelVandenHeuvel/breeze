import BreezeKit
import SwiftData
import SwiftUI

/// Logging for one workout: exercise strip, sets, last-session hint, chips,
/// pad and the Log set row, top to bottom. Used for the live workout, for
/// drafts, and for earlier workouts.
struct WorkoutScreen: View {
    @Bindable var session: WorkoutSession

    @Environment(\.modelContext) private var context
    @Environment(\.exerciseLibrary) private var library
    @AppStorage(SettingsKey.unit) private var unit = WeightUnit.pounds
    @AppStorage(SettingsKey.hand) private var hand = Hand.right
    @AppStorage(SettingsKey.haptics) private var hapticsEnabled = true
    @AppStorage(SettingsKey.barWeightKilograms) private var barWeightKilograms: Double?

    @State private var addingExercise = false
    @State private var exercisePendingRemoval: String?
    @State private var confirmingDelete = false

    private var barWeight: Weight {
        barWeightKilograms.map(Weight.init(kilograms:)) ?? BarWeight.standard(for: unit)
    }

    var body: some View {
        GeometryReader { geometry in
            VStack(spacing: 12) {
                ExerciseStrip(session: session, onAdd: { addingExercise = true }, onRemove: requestRemoval)
                    .padding(.top, 4)
                currentExercise
                ChipRow(session: session, hapticsEnabled: hapticsEnabled)
                    .padding(.horizontal)
                PadView(session: session, hapticsEnabled: hapticsEnabled)
                    .frame(height: geometry.size.height * 0.4)
                    .padding(.horizontal)
                BottomRow(session: session, hand: hand)
                    .padding(.horizontal)
                    .padding(.bottom, 8)
            }
        }
        .navigationTitle(session.workout?.displayName ?? String(localized: "New workout"))
        .navigationSubtitle(subtitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbar }
        .sheet(isPresented: $addingExercise) {
            ExercisePicker(suggestions: session.suggestions(), current: Set(session.exerciseIDs)) { id in
                session.addExercise(id)
            }
        }
        .confirmationDialog(
            removalTitle, isPresented: isConfirmingRemoval, titleVisibility: .visible, presenting: exercisePendingRemoval
        ) { id in
            Button("Remove", role: .destructive) { withAnimation { session.removeExercise(id) } }
        } message: { id in
            Text("Its ^[\(session.setCount(for: id)) logged set](inflect: true) will be deleted.")
        }
        .confirmationDialog("Delete this workout?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Delete Workout", role: .destructive) { session.deleteWorkout() }
        } message: {
            Text("All of its exercises and sets will be deleted.")
        }
        .sessionAlert($session.alert)
        .onAppear(perform: configure)
        .onChange(of: library) { configure() }
        .onChange(of: unit) { configure() }
        .onChange(of: barWeightKilograms) { configure() }
    }

    @ViewBuilder private var currentExercise: some View {
        if let id = session.selectedExerciseID {
            VStack(alignment: .leading, spacing: 8) {
                Text(session.library.name(for: id))
                    .font(.title2.weight(.bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.horizontal)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                    .gesture(switchExerciseSwipe)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("currentExerciseName")
                SetList(session: session)
                    .frame(maxHeight: .infinity)
                    .overlay(alignment: .bottom) {
                        UndoBanner(session: session)
                            .padding(.bottom, 4)
                    }
                    .animation(.snappy, value: session.undoableSet)
                LastSessionHint(session: session)
            }
            .frame(maxHeight: .infinity)
        } else {
            ContentUnavailableView {
                Label("No exercises", systemImage: "dumbbell")
            } description: {
                Text("Add a movement to start logging.")
            } actions: {
                Button("Add Movement") { addingExercise = true }
                    .buttonStyle(.borderedProminent)
            }
            .frame(maxHeight: .infinity)
        }
    }

    private var switchExerciseSwipe: some Gesture {
        DragGesture(minimumDistance: 24)
            .onEnded { value in
                guard abs(value.translation.width) > abs(value.translation.height) * 1.5 else { return }
                withAnimation(.snappy) { session.selectNeighbor(offset: value.translation.width < 0 ? 1 : -1) }
            }
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        if session.workout?.isLive == true {
            ToolbarItem(placement: .topBarTrailing) {
                Button("End") { session.endWorkout() }
                    .accessibilityIdentifier("endWorkoutButton")
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            Menu("More", systemImage: "ellipsis") {
                if session.workout == nil {
                    Button("Discard", systemImage: "xmark", role: .destructive) { session.discardDraft() }
                } else {
                    Button("Delete Workout", systemImage: "trash", role: .destructive) { confirmingDelete = true }
                }
            }
        }
    }

    /// The times, plus the day for a workout that didn't start today.
    private var subtitle: String {
        guard let workout = session.workout else {
            guard let day = session.draftDay else { return String(localized: "Starts when you log a set") }
            return String(localized: "\(SetFormat.day(day)) · Saves when you log a set")
        }
        let start = workout.startedAt.formatted(date: .omitted, time: .shortened)
        let times: String =
            switch workout.endedAt {
            case nil: String(localized: "Started \(start)")
            case let end? where end.timeIntervalSince(workout.startedAt) < 60: start
            case let end?: "\(start) – \(end.formatted(date: .omitted, time: .shortened))"
            }
        guard !Calendar.current.isDateInToday(workout.startedAt) else { return times }
        return "\(SetFormat.day(workout.startedAt)) · \(times)"
    }

    private var removalTitle: String {
        String(localized: "Remove \(exercisePendingRemoval.map(session.library.name(for:)) ?? "")?")
    }

    private var isConfirmingRemoval: Binding<Bool> {
        Binding(get: { exercisePendingRemoval != nil }, set: { if !$0 { exercisePendingRemoval = nil } })
    }

    /// Exercises with sets need a confirmation; empty ones go right away.
    private func requestRemoval(_ id: String) {
        if session.setCount(for: id) > 0 {
            exercisePendingRemoval = id
        } else {
            withAnimation { session.removeExercise(id) }
        }
    }

    private func configure() {
        session.configure(store: WorkoutStore(context: context), library: library, unit: unit, barWeight: barWeight)
    }
}

extension View {
    /// Shows a session problem with an OK button.
    func sessionAlert(_ alert: Binding<SessionAlert?>) -> some View {
        self.alert(
            alert.wrappedValue?.title ?? "",
            isPresented: Binding(get: { alert.wrappedValue != nil }, set: { if !$0 { alert.wrappedValue = nil } }),
            presenting: alert.wrappedValue
        ) { _ in
            Button("OK", role: .cancel) {}
        } message: { alert in
            Text(alert.message)
        }
    }
}

extension SessionAlert {
    fileprivate var title: String {
        switch self {
        case .dayFull: String(localized: "That day is full")
        case .futureDay: String(localized: "That day hasn't happened yet")
        case .saveFailed: String(localized: "Couldn't save")
        }
    }

    fileprivate var message: String {
        switch self {
        case .dayFull:
            String(
                localized:
                    "A day holds up to \(WorkoutRules.maxWorkoutsPerDay) workouts. Add this to one of that day's workouts instead.")
        case .futureDay: String(localized: "Workouts can go on today or an earlier day.")
        case .saveFailed: String(localized: "Something went wrong saving that change. Please try again.")
        }
    }
}
