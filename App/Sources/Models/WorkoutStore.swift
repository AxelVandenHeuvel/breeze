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
    /// Workouts can only be added to today or an earlier day.
    case futureDay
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

    /// Thumb-reachable suggestions for adding a movement, from recent workouts.
    func exerciseSuggestions(current: String?, excluding: Set<String>) -> [String] {
        ExerciseSuggestions.suggest(current: current, history: (try? recentHistory()) ?? [], excluding: excluding)
    }

    // MARK: Workout lifecycle

    /// When a workout started now on `day` begins: now for today, otherwise
    /// the current time of day on that day, so a workout added to an earlier
    /// day lands on its date.
    func startDate(on day: Date?) -> Date {
        let date = now()
        guard let day, !calendar.isDate(day, inSameDayAs: date) else { return date }
        let time = calendar.dateComponents([.hour, .minute, .second], from: date)
        return calendar.date(bySettingHour: time.hour ?? 12, minute: time.minute ?? 0, second: time.second ?? 0, of: day)
            ?? calendar.startOfDay(for: day)
    }

    /// Starts a workout with the given exercises.
    ///
    /// On today (`day` nil or today) the workout is live and any live workout
    /// ends. On an earlier day it is added as already ended, and the live
    /// workout carries on.
    /// - Throws: `WorkoutStoreError.dayFull` when the day already has the
    ///   maximum, `.futureDay` for a day after today.
    @discardableResult
    func startWorkout(exerciseIDs: [String], template: WorkoutTemplate? = nil, on day: Date? = nil) throws -> Workout {
        let today = now()
        let date = startDate(on: day)
        guard calendar.startOfDay(for: date) <= calendar.startOfDay(for: today) else { throw WorkoutStoreError.futureDay }
        guard WorkoutRules.canAddWorkout(toDayWith: try workouts(onDayOf: date).count) else {
            throw WorkoutStoreError.dayFull
        }
        let isToday = calendar.isDate(date, inSameDayAs: today)
        if isToday {
            for live in try liveWorkouts() {
                live.endedAt = today
            }
        }
        let workout = Workout(startedAt: date)
        context.insert(workout)
        if !isToday { workout.endedAt = date }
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
    func startWorkout(from template: WorkoutTemplate, on day: Date? = nil) throws -> Workout {
        try startWorkout(exerciseIDs: template.orderedExercises.map(\.exerciseID), template: template, on: day)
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

    /// Detaches a workout from its template: it turns gray, keeps the
    /// exercises that have logged sets, and drops the ones that don't.
    func removeTemplate(from workout: Workout) throws {
        guard workout.template != nil else { return }
        workout.template = nil
        let entries = workout.orderedEntries
        let empty = Set(
            WorkoutRules.entriesToRemoveOnTemplateUnlink(
                entries.map { (id: $0.persistentModelID, loggedSetCount: $0.sets?.count ?? 0) }))
        for entry in entries where empty.contains(entry.persistentModelID) {
            context.delete(entry)
        }
        try renumber(entries.filter { !empty.contains($0.persistentModelID) })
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
            weight: input.weight, reps: input.reps, setType: input.setType, rpe: input.rpe, note: input.note,
            loggedAt: logDate(in: workout), order: order)
        context.insert(set)
        set.entry = entry
        try context.save()
        return set
    }

    /// Now, unless the set goes into a workout from an earlier day: then
    /// right after that workout's latest activity, so it stays on its date.
    private func logDate(in workout: Workout) -> Date {
        let date = now()
        if workout.isLive || calendar.isDate(workout.startedAt, inSameDayAs: date) { return date }
        return max(workout.startedAt, workout.lastSetAt ?? workout.startedAt)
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
