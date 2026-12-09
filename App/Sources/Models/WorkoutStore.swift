import BreezeKit
import Foundation
import SwiftData

/// The values for a new or edited set.
struct SetInput: Equatable {
    var weight: Weight
    var reps: Int
    var setType: SetType = .working
    var rpe: RPE?
    var note: String?
}

enum WorkoutStoreError: Error, Equatable {
    /// The day already holds `WorkoutRules.maxWorkoutsPerDay` workouts.
    case dayFull
}

/// Reads and changes workouts, entries and sets. Every change is saved
/// before returning so it reaches iCloud promptly.
@MainActor
struct WorkoutStore {
    let context: ModelContext
    var now: () -> Date = { Date() }
    var calendar: Calendar = .current

    // MARK: Reading

    /// Workouts without an end, newest first. Normally zero or one, but two
    /// devices can each start one before syncing.
    func liveWorkouts() throws -> [Workout] {
        try context.fetch(
            FetchDescriptor<Workout>(predicate: #Predicate { $0.endedAt == nil }, sortBy: [SortDescriptor(\.startedAt, order: .reverse)]))
    }

    /// Workouts that started on the calendar day containing `date`, oldest first.
    func workouts(onDayOf date: Date) throws -> [Workout] {
        let start = calendar.startOfDay(for: date)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { return [] }
        return try context.fetch(
            FetchDescriptor<Workout>(
                predicate: #Predicate { $0.startedAt >= start && $0.startedAt < end }, sortBy: [SortDescriptor(\.startedAt)]))
    }

    /// The exercise's sets from its most recent workout that started before
    /// `date`, other than `excluded`. Empty if it was never logged.
    func lastSession(of exerciseID: String, before date: Date, excluding excluded: Workout?) throws -> [LoggedSet] {
        let entries = try context.fetch(FetchDescriptor<ExerciseEntry>(predicate: #Predicate { $0.exerciseID == exerciseID }))
        let latest =
            entries
            .filter { entry in
                guard let workout = entry.workout, workout != excluded, workout.startedAt < date else { return false }
                return !(entry.sets ?? []).isEmpty
            }
            .max { $0.workout!.startedAt < $1.workout!.startedAt }
        return latest?.orderedSets ?? []
    }

    /// Exercise IDs of recent workouts in workout order, most recent first.
    func recentHistory(limit: Int = 30) throws -> [[String]] {
        var descriptor = FetchDescriptor<Workout>(sortBy: [SortDescriptor(\.startedAt, order: .reverse)])
        descriptor.fetchLimit = limit
        return try context.fetch(descriptor).map { $0.orderedEntries.map(\.exerciseID) }
    }

    // MARK: Workout lifecycle

    /// Starts a workout with the given exercises, ending any live workout.
    /// - Throws: `WorkoutStoreError.dayFull` when today already has the maximum.
    @discardableResult
    func startWorkout(exerciseIDs: [String], template: WorkoutTemplate? = nil) throws -> Workout {
        let date = now()
        guard WorkoutRules.canAddWorkout(toDayWith: try workouts(onDayOf: date).count) else {
            throw WorkoutStoreError.dayFull
        }
        for live in try liveWorkouts() {
            live.endedAt = date
        }
        let workout = Workout(startedAt: date)
        context.insert(workout)
        workout.template = template
        for (order, id) in exerciseIDs.enumerated() {
            let entry = ExerciseEntry(exerciseID: id, order: order)
            context.insert(entry)
            entry.workout = workout
        }
        try context.save()
        return workout
    }

    /// Applies a template: a new workout with a copy of its exercise list.
    @discardableResult
    func startWorkout(from template: WorkoutTemplate) throws -> Workout {
        try startWorkout(exerciseIDs: template.orderedExercises.map(\.exerciseID), template: template)
    }

    func end(_ workout: Workout) throws {
        guard workout.isLive else { return }
        workout.endedAt = now()
        try context.save()
    }

    /// Ends live workouts with no set logged for `interval`, backdated to
    /// their last activity.
    func endExpiredWorkouts(interval: TimeInterval = WorkoutRules.defaultAutoEndInterval) throws {
        var changed = false
        for workout in try liveWorkouts() {
            if let end = WorkoutRules.autoEndDate(
                startedAt: workout.startedAt, lastSetAt: workout.lastSetAt, now: now(), interval: interval)
            {
                workout.endedAt = end
                changed = true
            }
        }
        if changed { try context.save() }
    }

    func delete(_ workout: Workout) throws {
        context.delete(workout)
        try context.save()
    }

    // MARK: Exercises

    /// Adds an exercise at the end of the workout, or returns its existing entry.
    @discardableResult
    func addExercise(_ exerciseID: String, to workout: Workout) throws -> ExerciseEntry {
        let entries = workout.orderedEntries
        if let existing = entries.first(where: { $0.exerciseID == exerciseID }) { return existing }
        let entry = ExerciseEntry(exerciseID: exerciseID, order: (entries.last?.order ?? -1) + 1)
        context.insert(entry)
        entry.workout = workout
        try context.save()
        return entry
    }

    /// Removes an exercise and its sets from its workout.
    func remove(_ entry: ExerciseEntry) throws {
        let workout = entry.workout
        context.delete(entry)
        try context.save()
        if let workout { try renumber(workout.orderedEntries) }
    }

    /// Moves an exercise to a new position in its workout's order.
    func move(_ entry: ExerciseEntry, to index: Int) throws {
        guard let workout = entry.workout else { return }
        var entries = workout.orderedEntries
        guard let from = entries.firstIndex(of: entry) else { return }
        entries.remove(at: from)
        entries.insert(entry, at: min(max(index, 0), entries.count))
        try renumber(entries)
    }

    private func renumber(_ entries: [ExerciseEntry]) throws {
        for (order, entry) in entries.enumerated() where entry.order != order {
            entry.order = order
        }
        try context.save()
    }

    // MARK: Sets

    /// Logs a set for an exercise, adding the exercise to the workout if needed.
    @discardableResult
    func logSet(_ input: SetInput, exerciseID: String, in workout: Workout) throws -> LoggedSet {
        let entry = try addExercise(exerciseID, to: workout)
        let order = (entry.orderedSets.last?.order ?? -1) + 1
        let set = LoggedSet(
            weight: input.weight, reps: input.reps, setType: input.setType, rpe: input.rpe, note: input.note, loggedAt: now(), order: order)
        context.insert(set)
        set.entry = entry
        try context.save()
        return set
    }

    func update(_ set: LoggedSet, with input: SetInput) throws {
        set.weight = input.weight
        set.reps = PadValues(weight: input.weight, reps: input.reps).reps
        set.setType = input.setType
        set.rpe = input.rpe
        set.note = input.note
        try context.save()
    }

    func delete(_ set: LoggedSet) throws {
        context.delete(set)
        try context.save()
    }
}
