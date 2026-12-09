import BreezeKit
import Foundation
import SwiftData
import Testing

@testable import Breeze

@MainActor
struct WorkoutStoreTests {
    let container = Persistence.makeContainer(inMemory: true)
    let start = Date(timeIntervalSince1970: 1_800_000_000)
    var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    func store(at date: Date) -> WorkoutStore {
        WorkoutStore(context: container.mainContext, now: { date }, calendar: calendar)
    }

    func input(_ pounds: Double, _ reps: Int) -> SetInput {
        SetInput(weight: Weight(pounds, .pounds), reps: reps)
    }

    @Test func startingWorkoutCopiesExercisesInOrderAndEndsTheLiveOne() throws {
        let first = try store(at: start).startWorkout(exerciseIDs: ["bench-press"])
        let second = try store(at: start + 60).startWorkout(exerciseIDs: ["back-squat", "deadlift"])

        #expect(first.endedAt == start + 60)
        #expect(second.isLive)
        #expect(second.orderedEntries.map(\.exerciseID) == ["back-squat", "deadlift"])
        #expect(try store(at: start + 60).liveWorkouts() == [second])
    }

    @Test func dayHoldsAtMostFourWorkouts() throws {
        for minute in 0..<4 {
            try store(at: start + Double(minute * 60)).startWorkout(exerciseIDs: [])
        }
        #expect(throws: WorkoutStoreError.dayFull) {
            try store(at: start + 600).startWorkout(exerciseIDs: [])
        }
        // The next day starts fresh.
        try store(at: start + 86_400).startWorkout(exerciseIDs: [])
    }

    @Test func loggingAddsSetsInOrderAndAddsMissingExercises() throws {
        let store = store(at: start)
        let workout = try store.startWorkout(exerciseIDs: ["bench-press"])
        try store.logSet(input(135, 10), exerciseID: "bench-press", in: workout)
        try store.logSet(input(185, 8), exerciseID: "bench-press", in: workout)
        try store.logSet(input(50, 12), exerciseID: "dumbbell-fly", in: workout)

        #expect(workout.orderedEntries.map(\.exerciseID) == ["bench-press", "dumbbell-fly"])
        #expect(workout.orderedEntries[0].orderedSets.map(\.reps) == [10, 8])
        #expect(workout.orderedEntries[0].orderedSets[1].weight.displayValue(in: .pounds, step: 5) == 185)
    }

    @Test func lastSessionIsTheMostRecentEarlierWorkoutWithSets() throws {
        let older = try store(at: start).startWorkout(exerciseIDs: [])
        try store(at: start).logSet(input(200, 5), exerciseID: "back-squat", in: older)
        let newer = try store(at: start + 86_400).startWorkout(exerciseIDs: [])
        try store(at: start + 86_400).logSet(input(225, 5), exerciseID: "back-squat", in: newer)
        try store(at: start + 86_400).logSet(input(230, 3), exerciseID: "back-squat", in: newer)
        // An empty entry must not hide the session before it.
        let empty = try store(at: start + 2 * 86_400).startWorkout(exerciseIDs: ["back-squat"])
        let current = try store(at: start + 3 * 86_400).startWorkout(exerciseIDs: ["back-squat"])

        let last = try store(at: start + 3 * 86_400).lastSession(of: "back-squat", before: current.startedAt, excluding: current)
        #expect(last.map(\.reps) == [5, 3])
        #expect(empty.orderedEntries.count == 1)
        // Viewing the older day looks further back, and finds nothing.
        #expect(try store(at: start).lastSession(of: "back-squat", before: older.startedAt, excluding: older).isEmpty)
    }

    @Test func autoEndBackdatesToLastSet() throws {
        let workout = try store(at: start).startWorkout(exerciseIDs: [])
        try store(at: start + 600).logSet(input(135, 5), exerciseID: "bench-press", in: workout)

        try store(at: start + 600 + WorkoutRules.defaultAutoEndInterval - 1).endExpiredWorkouts()
        #expect(workout.isLive)

        try store(at: start + 600 + WorkoutRules.defaultAutoEndInterval).endExpiredWorkouts()
        #expect(workout.endedAt == start + 600)
    }

    @Test func removingAndMovingExercisesKeepsOrderDense() throws {
        let store = store(at: start)
        let workout = try store.startWorkout(exerciseIDs: ["a", "b", "c", "d"])
        try store.logSet(input(100, 5), exerciseID: "b", in: workout)

        try store.remove(workout.orderedEntries[1])
        #expect(workout.orderedEntries.map(\.exerciseID) == ["a", "c", "d"])
        #expect(workout.orderedEntries.map(\.order) == [0, 1, 2])
        #expect(try container.mainContext.fetchCount(FetchDescriptor<LoggedSet>()) == 0)

        try store.move(workout.orderedEntries[2], to: 0)
        #expect(workout.orderedEntries.map(\.exerciseID) == ["d", "a", "c"])
    }

    @Test func addingAnExistingExerciseReturnsItsEntry() throws {
        let store = store(at: start)
        let workout = try store.startWorkout(exerciseIDs: ["a"])
        let entry = try store.addExercise("a", to: workout)
        #expect(entry == workout.orderedEntries.first)
        #expect(workout.orderedEntries.count == 1)
    }

    @Test func applyingTemplateCopiesItsExercises() throws {
        let context = container.mainContext
        let template = WorkoutTemplate(name: "Push", color: .red, createdAt: start)
        context.insert(template)
        for (order, id) in ["bench-press", "overhead-press"].enumerated() {
            let exercise = TemplateExercise(exerciseID: id, order: order)
            context.insert(exercise)
            exercise.template = template
        }

        let workout = try store(at: start).startWorkout(from: template)
        #expect(workout.template == template)
        #expect(workout.orderedEntries.map(\.exerciseID) == ["bench-press", "overhead-press"])

        // Editing the template afterwards leaves the workout alone.
        template.orderedExercises.first.map(context.delete)
        #expect(workout.orderedEntries.count == 2)
    }

    @Test func updatingASetChangesEveryField() throws {
        let store = store(at: start)
        let workout = try store.startWorkout(exerciseIDs: [])
        let set = try store.logSet(input(135, 5), exerciseID: "bench-press", in: workout)
        try store.update(
            set, with: SetInput(weight: Weight(140, .pounds), reps: 6, setType: .failure, rpe: RPE(9), note: "Paused"))

        #expect(set.weight.displayValue(in: .pounds, step: 5) == 140)
        #expect(set.reps == 6)
        #expect(set.setType == .failure)
        #expect(set.rpe == RPE(9))
        #expect(set.note == "Paused")
    }

    // MARK: Earlier days

    let day: TimeInterval = 86_400

    @Test func addingToAnEarlierDayKeepsTheLiveWorkoutAndLandsOnThatDate() throws {
        let live = try store(at: start).startWorkout(exerciseIDs: ["bench-press"])
        let earlier = try store(at: start + 60).startWorkout(exerciseIDs: ["deadlift"], on: start - 2 * day)

        // Same time of day, two days back, and already ended.
        #expect(earlier.startedAt == start + 60 - 2 * day)
        #expect(earlier.endedAt == earlier.startedAt)
        #expect(live.isLive)
        #expect(try store(at: start + 60).liveWorkouts() == [live])
        #expect(try store(at: start).workouts(onDayOf: start - 2 * day) == [earlier])
    }

    @Test func anEarlierDayHoldsAtMostFourWorkouts() throws {
        for minute in 0..<4 {
            try store(at: start + Double(minute * 60)).startWorkout(exerciseIDs: [], on: start - day)
        }
        #expect(throws: WorkoutStoreError.dayFull) {
            try store(at: start + 600).startWorkout(exerciseIDs: [], on: start - day)
        }
        // Today is a different day.
        try store(at: start + 600).startWorkout(exerciseIDs: [])
    }

    @Test func workoutsCannotGoOnALaterDay() throws {
        #expect(throws: WorkoutStoreError.futureDay) {
            try store(at: start).startWorkout(exerciseIDs: [], on: start + day)
        }
        #expect(try container.mainContext.fetchCount(FetchDescriptor<Workout>()) == 0)
    }

    @Test func setsLoggedIntoAnEarlierDayStayOnIt() throws {
        let earlier = try store(at: start).startWorkout(exerciseIDs: [], on: start - 3 * day)
        let first = try store(at: start).logSet(input(135, 5), exerciseID: "deadlift", in: earlier)
        let second = try store(at: start + 60).logSet(input(185, 5), exerciseID: "deadlift", in: earlier)

        #expect(first.loggedAt == earlier.startedAt)
        #expect(second.loggedAt == earlier.startedAt)
        #expect(calendar.isDate(try #require(earlier.lastSetAt), inSameDayAs: start - 3 * day))
        #expect(earlier.orderedEntries[0].orderedSets.map(\.reps) == [5, 5])
    }

    @Test func aLiveWorkoutFromBeforeMidnightLogsAtTheCurrentTime() throws {
        let live = try store(at: start).startWorkout(exerciseIDs: [])
        let set = try store(at: start + day).logSet(input(135, 5), exerciseID: "deadlift", in: live)

        #expect(set.loggedAt == start + day)
    }
}

struct ExerciseLibraryTests {
    @Test @MainActor func customExercisesAndOverlaysApply() throws {
        let container = Persistence.makeContainer(inMemory: true)
        let custom = CustomExercise(name: "Zercher Carry", equipment: .barbell, createdAt: .now)
        custom.setWeightStep(10, unit: .pounds)
        let older = ExerciseOverlay(exerciseID: "bench-press", updatedAt: Date(timeIntervalSince1970: 0))
        older.aliases = ["Flat bench"]
        older.setWeightStep(2.5, unit: .pounds)
        let newer = ExerciseOverlay(exerciseID: "bench-press", updatedAt: Date(timeIntervalSince1970: 100))
        newer.aliases = ["BP"]
        newer.setWeightStep(1.25, unit: .pounds)
        container.mainContext.insert(custom)
        container.mainContext.insert(older)
        container.mainContext.insert(newer)

        let library = ExerciseLibrary(customs: [custom], overlays: [newer, older])

        #expect(library.name(for: custom.exerciseID) == "Zercher Carry")
        #expect(library.weightStep(for: custom.exerciseID, in: .pounds) == 10)
        #expect(library.weightStep(for: custom.exerciseID, in: .kilograms) == 2.5)
        #expect(library.weightStep(for: "bench-press", in: .pounds) == 1.25)
        #expect(library.index.resolve("flat bench")?.id == "bench-press")
        #expect(library.index.resolve("BP")?.id == "bench-press")
        #expect(library.name(for: "custom:missing") == "Unknown exercise")
    }

}
