import Testing

@testable import BreezeKit

struct PadValuesTests {
    @Test func weightMovesByWholeSteps() {
        let values = PadValues(weight: Weight(225, .pounds), reps: 8)
        #expect(values.adjustingWeight(bySteps: 1, step: 5, unit: .pounds).weight.displayValue(in: .pounds, step: 5) == 230)
        #expect(values.adjustingWeight(bySteps: -3, step: 5, unit: .pounds).weight.displayValue(in: .pounds, step: 5) == 210)
    }

    @Test func weightNeverGoesBelowZero() {
        let values = PadValues(weight: Weight(5, .pounds), reps: 8)
        #expect(values.adjustingWeight(bySteps: -4, step: 5, unit: .pounds).weight == .zero)
        #expect(PadValues(weight: Weight(kilograms: -3), reps: 8).weight == .zero)
    }

    /// 100 kg is 220.46 lb, which shows as 220 with a 5 lb step. One step up
    /// must give 225 lb, not 225.46.
    @Test func weightFromOtherUnitSnapsToGridOnFirstMove() {
        let values = PadValues(weight: Weight(100, .kilograms), reps: 5)
        let moved = values.adjustingWeight(bySteps: 1, step: 5, unit: .pounds)
        #expect(moved.weight.value(in: .pounds) == 225)
    }

    @Test func untouchedWeightKeepsFullPrecision() {
        let values = PadValues(weight: Weight(100, .kilograms), reps: 5)
        #expect(values.adjustingWeight(bySteps: 0, step: 5, unit: .pounds).weight.kilograms == 100)
    }

    @Test func repsStayBetweenOneAndHundred() {
        let values = PadValues(weight: .zero, reps: 2)
        #expect(values.adjustingReps(bySteps: -5).reps == 1)
        #expect(values.adjustingReps(bySteps: 500).reps == 100)
        #expect(values.adjustingReps(bySteps: 3).reps == 5)
    }

    @Test func milestones() {
        #expect(PadValues.isWeightMilestone(50, step: 5))
        #expect(PadValues.isWeightMilestone(100, step: 5))
        #expect(!PadValues.isWeightMilestone(45, step: 5))
        #expect(!PadValues.isWeightMilestone(0, step: 5))
        #expect(PadValues.isWeightMilestone(25, step: 2.5))
        #expect(!PadValues.isWeightMilestone(22.5, step: 2.5))
        #expect(PadValues.isRepsMilestone(10))
        #expect(!PadValues.isRepsMilestone(8))
    }
}

struct PadTrackerTests {
    /// Slow drags: one step per step distance, no acceleration.
    let slow = 100.0

    @Test func waitsForLockDistanceBeforeChoosingAxis() {
        var tracker = PadTracker()
        #expect(tracker.update(translationX: 3, translationY: -4, velocityX: 0, velocityY: slow) == 0)
        #expect(tracker.axis == nil)
    }

    @Test func dragUpAddsWeightSteps() {
        var tracker = PadTracker()
        var steps = 0
        for offset in stride(from: -4.0, through: -48, by: -4) {
            steps += tracker.update(translationX: 0, translationY: offset, velocityX: 0, velocityY: slow)
        }
        #expect(tracker.axis == .weight)
        #expect(steps == 3)  // 48 points / 16 per step
    }

    @Test func dragRightAddsRepsAndDragLeftRemovesThem() {
        var tracker = PadTracker()
        #expect(tracker.update(translationX: 56, translationY: 0, velocityX: slow, velocityY: 0) == 2)
        #expect(tracker.axis == .reps)
        #expect(tracker.update(translationX: 0, translationY: 0, velocityX: slow, velocityY: 0) == -2)
    }

    @Test func axisStaysLockedWhenDragTurns() {
        var tracker = PadTracker()
        _ = tracker.update(translationX: 0, translationY: -20, velocityX: 0, velocityY: slow)
        let steps = tracker.update(translationX: 200, translationY: -20, velocityX: slow, velocityY: 0)
        #expect(tracker.axis == .weight)
        #expect(steps == 0)
    }

    @Test func fastDragsCoverMoreSteps() {
        var slowTracker = PadTracker()
        var fastTracker = PadTracker()
        let slowSteps = slowTracker.update(translationX: 0, translationY: -160, velocityX: 0, velocityY: slow)
        let fastSteps = fastTracker.update(translationX: 0, translationY: -160, velocityX: 0, velocityY: 3_000)
        #expect(slowSteps == 10)
        #expect(fastSteps == 40)  // capped at the 4x maximum multiplier
    }

    @Test func multiplierRampsBetweenStartAndFullSpeed() {
        let tracker = PadTracker()
        #expect(tracker.multiplier(forSpeed: 0) == 1)
        #expect(tracker.multiplier(forSpeed: 500) == 1)
        #expect(tracker.multiplier(forSpeed: 1_250) == 2.5)
        #expect(tracker.multiplier(forSpeed: 9_000) == 4)
    }
}

struct SetPrefillTests {
    let defaults = PadValues(weight: Weight(45, .pounds), reps: 8)
    let last = [
        SetSnapshot(weight: Weight(135, .pounds), reps: 10, setType: .warmUp),
        SetSnapshot(weight: Weight(225, .pounds), reps: 8),
        SetSnapshot(weight: Weight(225, .pounds), reps: 7),
    ]

    @Test func usesMatchingSetFromLastSession() {
        let today = [SetSnapshot(weight: Weight(135, .pounds), reps: 10)]
        let values = SetPrefill.values(lastSession: last, today: today, emptyDefaults: defaults)
        #expect(values == PadValues(weight: Weight(225, .pounds), reps: 8))
    }

    @Test func usesTodaysMostRecentSetPastLastSessionCount() {
        let today = last + [SetSnapshot(weight: Weight(230, .pounds), reps: 5)]
        let values = SetPrefill.values(lastSession: last, today: today, emptyDefaults: defaults)
        #expect(values == PadValues(weight: Weight(230, .pounds), reps: 5))
    }

    @Test func usesTodaysSetsWhenNoLastSession() {
        let today = [SetSnapshot(weight: Weight(60, .kilograms), reps: 12)]
        #expect(
            SetPrefill.values(lastSession: [], today: today, emptyDefaults: defaults) == PadValues(weight: Weight(60, .kilograms), reps: 12)
        )
    }

    @Test func usesEmptyDefaultsForNeverLoggedExercise() {
        #expect(SetPrefill.values(lastSession: [], today: [], emptyDefaults: defaults) == defaults)
    }

    @Test func emptyDefaultsStartBarbellAtTheBar() {
        #expect(SetPrefill.emptyDefaults(equipment: .barbell, barWeight: Weight(20, .kilograms)).weight == Weight(20, .kilograms))
        #expect(SetPrefill.emptyDefaults(equipment: .dumbbell, barWeight: Weight(20, .kilograms)).weight == .zero)
        #expect(SetPrefill.emptyDefaults(equipment: .cable, barWeight: .zero).reps == 8)
    }

    @Test func hintFollowsNextSetNumberThenStaysOnFinalSet() {
        #expect(SetPrefill.hintSet(lastSession: last, todayCount: 0) == last[0])
        #expect(SetPrefill.hintSet(lastSession: last, todayCount: 2) == last[2])
        #expect(SetPrefill.hintSet(lastSession: last, todayCount: 9) == last[2])
        #expect(SetPrefill.hintSet(lastSession: [], todayCount: 0) == nil)
    }

    @Test func standardBarWeights() {
        #expect(BarWeight.standard(for: .pounds).value(in: .pounds) == 45)
        #expect(BarWeight.standard(for: .kilograms).kilograms == 20)
    }
}

struct ExerciseSuggestionsTests {
    @Test func followersOfCurrentExerciseComeFirstByFrequency() {
        let history = [
            ["squat", "leg-press", "curl"],
            ["squat", "lunge"],
            ["squat", "leg-press"],
        ]
        let result = ExerciseSuggestions.suggest(current: "squat", history: history, excluding: ["squat"])
        #expect(result == ["leg-press", "lunge", "curl"])
    }

    @Test func frequencyTiesGoToTheMoreRecentFollower() {
        let history = [["bench", "fly"], ["bench", "dip"]]
        #expect(ExerciseSuggestions.suggest(current: "bench", history: history, excluding: []).prefix(2) == ["fly", "dip"])
    }

    @Test func withoutCurrentExerciseSuggestsRecentOnes() {
        let history = [["row", "curl"], ["bench", "row"]]
        #expect(ExerciseSuggestions.suggest(current: nil, history: history, excluding: ["curl"]) == ["row", "bench"])
    }

    @Test func respectsLimit() {
        let history = [["a", "b", "c", "d"]]
        #expect(ExerciseSuggestions.suggest(current: nil, history: history, excluding: [], limit: 2) == ["a", "b"])
    }
}

struct ExerciseSearchTests {
    let index = ExerciseIndex()

    @Test func namePrefixMatchesRankFirst() {
        let names = index.search("bench").map(\.name)
        #expect(names.first == "Bench Dip")
        #expect(names.contains("Bench Press"))
        #expect(names.firstIndex(of: "Bench Press")! < names.firstIndex(of: "Incline Bench Press")!)
    }

    @Test func matchesEveryWordInAnyOrder() {
        let names = index.search("press incline").map(\.name)
        #expect(names.contains("Incline Bench Press"))
        #expect(!names.contains("Bench Press"))
    }

    @Test func matchesAliases() {
        #expect(index.search("ATG").map(\.id) == ["back-squat"])
    }

    @Test func emptyQueryListsEverythingByName() {
        let all = index.search("  ")
        #expect(all.count == index.exercises.count)
        #expect(all.map(\.name) == all.map(\.name).sorted { $0.localizedStandardCompare($1) == .orderedAscending })
    }
}
