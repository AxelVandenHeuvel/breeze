import BreezeKit
import Foundation
import SwiftData
import Testing

@testable import Breeze

@MainActor
struct WorkoutSessionTests {
    let container = Persistence.makeContainer(inMemory: true)
    let start = Date(timeIntervalSince1970: 1_800_000_000)

    func store(at date: Date) -> WorkoutStore {
        WorkoutStore(context: container.mainContext, now: { date })
    }

    func session(_ workout: Workout? = nil, draft: [String] = [], at date: Date? = nil) -> WorkoutSession {
        let session = WorkoutSession(workout: workout, draftExerciseIDs: draft)
        session.configure(store: store(at: date ?? start), library: ExerciseLibrary(), unit: .pounds, barWeight: Weight(45, .pounds))
        return session
    }

    func pounds(_ session: WorkoutSession) -> Double {
        session.pad.weight.displayValue(in: .pounds, step: 5)
    }

    @Test func draftStartsWorkoutOnFirstSet() throws {
        let session = session(draft: ["back-squat"])
        #expect(session.workout == nil)
        #expect(pounds(session) == 45)  // empty bar for a never-logged barbell lift

        session.adjustWeight(bySteps: 18)
        session.logSet()

        let workout = try #require(session.workout)
        #expect(workout.isLive)
        #expect(session.currentSets.map { $0.weight.displayValue(in: .pounds, step: 5) } == [135])
        #expect(session.undoableSet != nil)
    }

    @Test func undoingTheFirstSetRemovesTheWorkoutAndKeepsTheDraft() throws {
        let session = session(draft: ["back-squat", "leg-press"])
        session.logSet()
        session.undo()

        #expect(session.workout == nil)
        #expect(session.exerciseIDs == ["back-squat", "leg-press"])
        #expect(try container.mainContext.fetchCount(FetchDescriptor<Workout>()) == 0)
        #expect(!session.isClosed)
    }

    @Test func undoingALaterSetKeepsTheWorkout() throws {
        let session = session(draft: ["back-squat"])
        session.logSet()
        session.logSet()
        session.undo()

        #expect(session.workout != nil)
        #expect(session.currentSets.count == 1)
    }

    @Test func prefillsFromLastSessionSetBySet() throws {
        let earlier = try store(at: start).startWorkout(exerciseIDs: [])
        for (weight, reps) in [(135.0, 10), (225.0, 5)] {
            try store(at: start).logSet(SetInput(weight: Weight(weight, .pounds), reps: reps), exerciseID: "back-squat", in: earlier)
        }
        try store(at: start).end(earlier)

        let session = session(draft: ["back-squat"], at: start + 86_400)
        #expect(pounds(session) == 135)
        #expect(session.pad.reps == 10)
        session.logSet()
        #expect(pounds(session) == 225)
        #expect(session.pad.reps == 5)
        // Past last session's count, repeat today's most recent set.
        session.adjustReps(bySteps: -2)
        session.logSet()
        #expect(pounds(session) == 225)
        #expect(session.pad.reps == 3)
    }

    @Test func setTypeAndNoteCarryForwardButRPEResets() {
        let session = session(draft: ["back-squat"])
        session.setType = .warmUp
        session.note = "Belt"
        session.rpe = RPE(8)
        session.logSet()

        #expect(session.setType == .warmUp)
        #expect(session.note == "Belt")
        #expect(session.rpe == nil)
        #expect(session.currentSets.first?.rpe == RPE(8))
    }

    @Test func editingASetKeepsTheNextSetsValues() throws {
        let session = session(draft: ["back-squat"])
        session.logSet()
        let logged = try #require(session.currentSets.first)
        session.adjustWeight(bySteps: 4)
        session.rpe = RPE(9)

        session.beginEdit(logged)
        #expect(pounds(session) == 45)
        session.adjustReps(bySteps: 2)
        session.saveEdit()

        #expect(logged.reps == 10)
        #expect(pounds(session) == 65)
        #expect(session.rpe == RPE(9))
        #expect(session.editingSet == nil)
    }

    @Test func switchingExercisesCarriesThatExercisesTypeAndNote() {
        let session = session(draft: ["back-squat", "leg-press"])
        session.setType = .warmUp
        session.logSet()
        session.select("leg-press")
        #expect(session.setType == .working)
        session.select("back-squat")
        #expect(session.setType == .warmUp)
    }

    @Test func removingTheSelectedExerciseCarriesTheNeighborsTypeAndNote() {
        let session = session(draft: ["back-squat", "leg-press"])
        session.setType = .warmUp
        session.note = "Belt"
        session.rpe = RPE(8)
        session.logSet()

        session.removeExercise("back-squat")

        #expect(session.selectedExerciseID == "leg-press")
        #expect(session.setType == .working)
        #expect(session.note == nil)
        #expect(session.rpe == nil)
    }

    @Test func reopeningAWorkoutCarriesTheFirstExercisesTypeAndNote() throws {
        let workout = try store(at: start).startWorkout(exerciseIDs: ["back-squat", "leg-press"])
        try store(at: start).logSet(
            SetInput(weight: Weight(135, .pounds), reps: 5, setType: .warmUp, rpe: RPE(7), note: "Belt"),
            exerciseID: "back-squat", in: workout)

        let session = session(workout)

        #expect(session.selectedExerciseID == "back-squat")
        #expect(session.setType == .warmUp)
        #expect(session.note == "Belt")
        #expect(session.rpe == nil)
    }

    @Test func deletingASetOrRemovingAnotherExerciseKeepsTheDialedPad() throws {
        let session = session(draft: ["back-squat", "leg-press"])
        session.logSet()
        session.logSet()
        let mistake = try #require(session.currentSets.first)
        session.adjustWeight(bySteps: 2)
        session.adjustReps(bySteps: 3)

        session.delete(mistake)
        #expect(session.currentSets.count == 1)
        #expect(pounds(session) == 55)
        #expect(session.pad.reps == 11)

        session.removeExercise("leg-press")
        #expect(session.exerciseIDs == ["back-squat"])
        #expect(pounds(session) == 55)
        #expect(session.pad.reps == 11)
    }

    @Test func removingTheSelectedExerciseSelectsItsNeighbor() {
        let session = session(draft: ["a", "b", "c"])
        session.select("b")
        session.removeExercise("b")
        #expect(session.exerciseIDs == ["a", "c"])
        #expect(session.selectedExerciseID == "c")
    }

    @Test func endingClosesTheSession() throws {
        let session = session(draft: ["back-squat"])
        session.logSet()
        session.endWorkout()
        #expect(session.isClosed)
        #expect(try store(at: start).liveWorkouts().isEmpty)
    }

    @Test func fullDayShowsAnAlertInsteadOfLogging() throws {
        for minute in 0..<WorkoutRules.maxWorkoutsPerDay {
            try store(at: start + Double(minute * 60)).startWorkout(exerciseIDs: [])
        }
        let session = session(draft: ["back-squat"], at: start + 600)
        session.logSet()
        #expect(session.alert == .dayFull)
        #expect(session.workout == nil)
    }

    @Test func draftForAnEarlierDayAddsAnEndedWorkoutThere() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let store = WorkoutStore(context: container.mainContext, now: { start }, calendar: calendar)
        let twoDaysAgo = start - 2 * 86_400

        // Bench three days ago, and again today after the day being filled in.
        let older = try store.startWorkout(exerciseIDs: [], on: start - 3 * 86_400)
        try store.logSet(SetInput(weight: Weight(100, .pounds), reps: 5), exerciseID: "bench-press", in: older)
        let today = try store.startWorkout(exerciseIDs: [])
        try store.logSet(SetInput(weight: Weight(200, .pounds), reps: 5), exerciseID: "bench-press", in: today)

        let session = WorkoutSession(workout: nil, draftExerciseIDs: ["bench-press"], draftDay: twoDaysAgo)
        session.configure(store: store, library: ExerciseLibrary(), unit: .pounds, barWeight: Weight(45, .pounds))

        // Last session is the one before that day, not today's.
        #expect(pounds(session) == 100)

        session.logSet()
        let workout = try #require(session.workout)
        #expect(calendar.isDate(workout.startedAt, inSameDayAs: twoDaysAgo))
        #expect(!workout.isLive)
        #expect(today.isLive)
    }
}
