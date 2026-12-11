import BreezeKit
import Foundation
import SwiftData

/// State and actions for one workout screen: the selected exercise, the pad,
/// the chips, editing and undo.
///
/// A session starts either from an existing workout or as a draft: a list of
/// exercises with no workout yet. A draft becomes a workout when its first
/// set is logged, because a workout starts on its first set.
@MainActor
@Observable
final class WorkoutSession {
    private(set) var workout: Workout?
    private(set) var draftExerciseIDs: [String]
    /// The earlier day a draft's workout goes on, or nil for today.
    let draftDay: Date?
    private(set) var selectedExerciseID: String?

    private(set) var pad = PadValues(weight: .zero, reps: PadValues.defaultReps)
    var setType = SetType.working
    var rpe: RPE?
    var note: String?

    /// The set being edited with the pad, if any.
    private(set) var editingSet: LoggedSet?
    /// The most recently logged set while its Undo banner shows.
    private(set) var undoableSet: LoggedSet?
    /// Changes on every log so the banner's timer restarts.
    private(set) var undoGeneration = 0
    /// Last session's sets for the selected exercise.
    private(set) var lastSession: [LoggedSet] = []
    /// True once the workout is ended or deleted; the screen goes away.
    private(set) var isClosed = false
    /// A problem to show the user.
    var alert: SessionAlert?

    @ObservationIgnored private var store: WorkoutStore?
    @ObservationIgnored private var undoStartedWorkout = false
    /// True once the user moves the pad, until the next pre-fill.
    @ObservationIgnored private var padTouched = false
    /// The next set's values, kept while a logged set is being edited.
    @ObservationIgnored private var stashedNext: NextSet?

    private struct NextSet {
        var pad: PadValues
        var setType: SetType
        var rpe: RPE?
        var note: String?
        var padTouched: Bool
    }
    private(set) var library = ExerciseLibrary()
    private(set) var unit = WeightUnit.pounds
    @ObservationIgnored private var barWeight = BarWeight.standard(for: .pounds)

    init(workout: Workout?, draftExerciseIDs: [String] = [], draftDay: Date? = nil) {
        self.workout = workout
        self.draftExerciseIDs = draftExerciseIDs
        self.draftDay = draftDay
    }

    // MARK: Derived state

    var exerciseIDs: [String] {
        workout?.orderedEntries.map(\.exerciseID) ?? draftExerciseIDs
    }

    var selectedEntry: ExerciseEntry? {
        workout?.orderedEntries.first { $0.exerciseID == selectedExerciseID }
    }

    /// The selected exercise's sets in this workout.
    var currentSets: [LoggedSet] {
        selectedEntry?.orderedSets ?? []
    }

    /// An exercise's sets in this workout, in order.
    func sets(for exerciseID: String) -> [LoggedSet] {
        workout?.orderedEntries.first { $0.exerciseID == exerciseID }?.orderedSets ?? []
    }

    var weightStep: Double {
        selectedExerciseID.map { library.weightStep(for: $0, in: unit) } ?? Equipment.other.defaultStep(in: unit)
    }

    /// What the collapsed "Last" hint shows.
    var hintSet: SetSnapshot? {
        SetPrefill.hintSet(lastSession: lastSession.map(\.snapshot), todayCount: currentSets.count)
    }

    func setCount(for exerciseID: String) -> Int {
        workout?.orderedEntries.first { $0.exerciseID == exerciseID }?.sets?.count ?? 0
    }

    // MARK: Setup

    /// Supplies the environment. Call on appear and whenever these change.
    func configure(store: WorkoutStore, library: ExerciseLibrary, unit: WeightUnit, barWeight: Weight) {
        self.store = store
        self.library = library
        self.unit = unit
        self.barWeight = barWeight
        if selectedExerciseID == nil || !exerciseIDs.contains(selectedExerciseID ?? "") {
            changeSelection(to: exerciseIDs.first)
        }
        // A new custom exercise can reach the library after it is selected, so
        // pre-fill again, but never over values the user is dialing in.
        refresh()
    }

    /// Follows a workout that changed outside this session, such as one
    /// another device started or a template applied elsewhere.
    func adopt(_ workout: Workout) {
        guard workout != self.workout else { return }
        self.workout = workout
        draftExerciseIDs = []
        cancelEdit()
        undoableSet = nil
        if !exerciseIDs.contains(selectedExerciseID ?? "") { changeSelection(to: exerciseIDs.first) }
        refresh()
    }

    // MARK: Exercises

    func select(_ exerciseID: String) {
        guard exerciseID != selectedExerciseID else { return }
        changeSelection(to: exerciseID)
        refresh()
    }

    func addExercise(_ exerciseID: String) {
        if let workout, let store {
            perform { try store.addExercise(exerciseID, to: workout) }
        } else if !draftExerciseIDs.contains(exerciseID) {
            draftExerciseIDs.append(exerciseID)
        }
        select(exerciseID)
    }

    func removeExercise(_ exerciseID: String) {
        let ids = exerciseIDs
        if selectedExerciseID == exerciseID, let index = ids.firstIndex(of: exerciseID) {
            let remaining = ids.filter { $0 != exerciseID }
            changeSelection(to: remaining.isEmpty ? nil : remaining[min(index, remaining.count - 1)])
        }
        if let workout, let store, let entry = workout.orderedEntries.first(where: { $0.exerciseID == exerciseID }) {
            if undoableSet?.entry == entry { undoableSet = nil }
            perform { try store.remove(entry) }
        } else {
            draftExerciseIDs.removeAll { $0 == exerciseID }
        }
        refresh()
    }

    func moveExercise(_ exerciseID: String, to index: Int) {
        if let workout, let store, let entry = workout.orderedEntries.first(where: { $0.exerciseID == exerciseID }) {
            perform { try store.move(entry, to: index) }
        } else if let from = draftExerciseIDs.firstIndex(of: exerciseID) {
            draftExerciseIDs.remove(at: from)
            draftExerciseIDs.insert(exerciseID, at: min(max(index, 0), draftExerciseIDs.count))
        }
    }

    /// Suggestions for "Add movement", from recent workouts.
    func suggestions() -> [String] {
        store?.exerciseSuggestions(current: selectedExerciseID, excluding: Set(exerciseIDs)) ?? []
    }

    // MARK: Pad

    /// Applies pad steps. Returns true when the value changed, for haptics.
    @discardableResult
    func adjustWeight(bySteps steps: Int) -> Bool {
        let next = pad.adjustingWeight(bySteps: steps, step: weightStep, unit: unit)
        guard next != pad else { return false }
        pad = next
        padTouched = true
        return true
    }

    @discardableResult
    func adjustReps(bySteps steps: Int) -> Bool {
        let next = pad.adjustingReps(bySteps: steps)
        guard next != pad else { return false }
        pad = next
        padTouched = true
        return true
    }

    var displayWeight: Double {
        pad.weight.displayValue(in: unit, step: weightStep)
    }

    // MARK: Logging

    private var input: SetInput {
        SetInput(weight: pad.weight, reps: pad.reps, setType: setType, rpe: rpe, note: note)
    }

    func logSet() {
        guard let store, let exerciseID = selectedExerciseID else { return }
        if editingSet != nil {
            saveEdit()
            return
        }
        perform {
            let startsWorkout = workout == nil
            if startsWorkout {
                workout = try store.startWorkout(exerciseIDs: draftExerciseIDs, on: draftDay)
                draftExerciseIDs = []
            }
            guard let workout else { return }
            undoableSet = try store.logSet(input, exerciseID: exerciseID, in: workout)
            undoStartedWorkout = startsWorkout
            undoGeneration += 1
            rpe = nil
            padTouched = false
            refresh()
        }
    }

    /// Removes the set behind the Undo banner. If that set started the
    /// workout, the workout goes too and the screen returns to a draft.
    func undo() {
        guard let store, let set = undoableSet else { return }
        undoableSet = nil
        perform {
            try store.delete(set)
            if undoStartedWorkout, let workout, workout.allSets.isEmpty {
                draftExerciseIDs = workout.orderedEntries.map(\.exerciseID)
                self.workout = nil
                try store.delete(workout)
            }
            refresh()
        }
    }

    /// Hides the Undo banner once its time is up, unless a newer set replaced it.
    func expireUndo(generation: Int) {
        if generation == undoGeneration { undoableSet = nil }
    }

    func delete(_ set: LoggedSet) {
        guard let store else { return }
        if undoableSet == set { undoableSet = nil }
        if editingSet == set { cancelEdit() }
        perform { try store.delete(set) }
        refresh()
    }

    // MARK: Editing

    /// Loads a logged set into the pad and chips for editing. What was dialed
    /// in for the next set comes back when editing finishes.
    func beginEdit(_ set: LoggedSet) {
        if editingSet == nil {
            stashedNext = NextSet(pad: pad, setType: setType, rpe: rpe, note: note, padTouched: padTouched)
        }
        editingSet = set
        pad = PadValues(weight: set.weight, reps: set.reps)
        setType = set.setType
        rpe = set.rpe
        note = set.note
    }

    func saveEdit() {
        guard let store, let set = editingSet else { return }
        perform { try store.update(set, with: input) }
        finishEditing()
    }

    func cancelEdit() {
        guard editingSet != nil else { return }
        finishEditing()
    }

    private func finishEditing() {
        editingSet = nil
        if let stashed = stashedNext {
            stashedNext = nil
            pad = stashed.pad
            setType = stashed.setType
            rpe = stashed.rpe
            note = stashed.note
            padTouched = stashed.padTouched
        }
        refresh()
    }

    // MARK: Workout

    func endWorkout() {
        guard let store, let workout else { return }
        perform { try store.end(workout) }
        isClosed = true
    }

    /// Deletes the workout and closes the session. `store` is for screens
    /// that show the workout without configuring the session first.
    func deleteWorkout(using store: WorkoutStore? = nil) {
        guard let store = store ?? self.store else { return }
        if let workout {
            self.workout = nil
            undoableSet = nil
            editingSet = nil
            perform { try store.delete(workout) }
        }
        isClosed = true
    }

    /// Detaches the workout from its template, dropping exercises with no
    /// sets. Selection moves on if the selected exercise went with them.
    func removeTemplate() {
        guard let store, let workout else { return }
        perform { try store.removeTemplate(from: workout) }
        if !exerciseIDs.contains(selectedExerciseID ?? "") {
            changeSelection(to: exerciseIDs.first)
        }
        refresh()
    }

    /// Closes a draft without saving anything.
    func discardDraft() {
        guard workout == nil else { return }
        isClosed = true
    }

    // MARK: Private

    /// Selects an exercise. Set type and note carry forward from that
    /// exercise's last set in this workout; RPE starts empty. Editing a set
    /// ends, because the set being edited belongs to the selected exercise.
    private func changeSelection(to exerciseID: String?) {
        cancelEdit()
        selectedExerciseID = exerciseID
        padTouched = false
        let previous = currentSets.last
        setType = previous?.setType ?? .working
        note = previous?.note
        rpe = nil
    }

    /// Reloads last session and pre-fills the pad for the next set, unless
    /// the user has already dialed it in.
    private func refresh() {
        guard let store, let exerciseID = selectedExerciseID else {
            lastSession = []
            return
        }
        lastSession =
            (try? store.lastSession(of: exerciseID, before: workout?.startedAt ?? store.startDate(on: draftDay), excluding: workout)) ?? []
        guard editingSet == nil, !padTouched else { return }
        let defaults = SetPrefill.emptyDefaults(equipment: library.equipment(for: exerciseID), barWeight: barWeight)
        pad = SetPrefill.values(lastSession: lastSession.map(\.snapshot), today: currentSets.map(\.snapshot), emptyDefaults: defaults)
    }

    private func perform(_ action: () throws -> Void) {
        do {
            try action()
        } catch {
            alert = SessionAlert(error)
        }
    }
}

enum SessionAlert: Identifiable {
    /// The day already has the maximum number of workouts.
    case dayFull
    /// The workout would go on a day after today.
    case futureDay
    /// The store refused a change.
    case saveFailed

    var id: Self { self }

    /// The alert for an error thrown by `WorkoutStore`.
    init(_ error: any Error) {
        self =
            switch error as? WorkoutStoreError {
            case .dayFull: .dayFull
            case .futureDay: .futureDay
            case nil: .saveFailed
            }
    }
}
