import XCTest

/// The core loop: pick a movement, dial in a set with the pad, log it, undo it.
final class LoggingTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// Launches with an empty in-memory store and opens the named movement.
    @MainActor
    private func launchAndAdd(search query: String, pick exerciseID: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()
        app.buttons["addMovementButton"].tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText(query)
        app.buttons["exercise-\(exerciseID)"].firstMatch.tap()
        return app
    }

    @MainActor
    func testLogSetWithPadThenUndo() throws {
        let app = launchAndAdd(search: "bench press", pick: "bench-press")

        XCTAssertEqual(app.buttons["currentExerciseName"].label, "Bench Press")
        let pad = app.otherElements["pad"]
        XCTAssertTrue(pad.waitForExistence(timeout: 5))
        XCTAssertEqual(pad.value as? String, "45 lb, 8 reps")

        // Drag up for weight. The exact number of steps depends on drag speed,
        // so check direction rather than an exact value.
        let center = pad.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
        center.press(forDuration: 0.1, thenDragTo: pad.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2)))
        let dialed = try XCTUnwrap(pad.value as? String)
        XCTAssertNotEqual(dialed, "45 lb, 8 reps")
        XCTAssertTrue(dialed.hasSuffix("8 reps"), "a vertical drag must not change reps: \(dialed)")

        app.buttons["logSetButton"].tap()
        XCTAssertTrue(app.buttons["setRow"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["endWorkoutButton"].exists)

        app.buttons["undoButton"].tap()
        XCTAssertTrue(app.buttons["setRow"].waitForNonExistence(timeout: 5))
        // Undoing the only set removes the workout but keeps the movement.
        XCTAssertFalse(app.buttons["endWorkoutButton"].exists)
        XCTAssertEqual(app.buttons["currentExerciseName"].label, "Bench Press")
    }

    @MainActor
    func testEndingWorkoutListsItUnderEarlierToday() throws {
        let app = launchAndAdd(search: "deadlift", pick: "deadlift")

        app.buttons["logSetButton"].tap()
        app.buttons["endWorkoutButton"].tap()

        XCTAssertTrue(app.staticTexts["Earlier today"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["addMovementButton"].exists)
    }

    /// An ended workout opens to read, not to the pad. Edit brings the pad
    /// up, and deleting from the read-only view goes back to the day
    /// without passing through the logging screen.
    @MainActor
    func testEarlierWorkoutTodayOpensReadOnlyAndDeletes() throws {
        let app = launchAndAdd(search: "deadlift", pick: "deadlift")
        app.buttons["logSetButton"].tap()
        app.buttons["endWorkoutButton"].tap()
        XCTAssertTrue(app.staticTexts["Earlier today"].waitForExistence(timeout: 5))

        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Workout'")).firstMatch.tap()
        let edit = app.buttons["editWorkoutButton"]
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Deadlift"].exists)
        XCTAssertFalse(app.otherElements["pad"].exists)

        edit.tap()
        XCTAssertTrue(app.otherElements["pad"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["endWorkoutButton"].exists)
        app.buttons["doneEditingButton"].tap()
        XCTAssertTrue(edit.waitForExistence(timeout: 5))

        app.buttons["More"].tap()
        app.buttons["Delete Workout"].firstMatch.tap()
        app.buttons.matching(NSPredicate(format: "label == 'Delete Workout'")).allElementsBoundByIndex.last!.tap()
        for _ in 0..<5 {
            XCTAssertFalse(app.otherElements["pad"].exists, "the pad showed while deleting")
        }
        XCTAssertTrue(app.buttons["addMovementButton"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Earlier today"].exists)
    }

    /// Exercises stack top to bottom, each with its sets beside it, so a
    /// workout reads at a glance without switching.
    @MainActor
    func testEveryExerciseShowsItsSetsInTheList() throws {
        let app = launchAndAdd(search: "bench press", pick: "bench-press")
        app.buttons["logSetButton"].tap()
        app.buttons["logSetButton"].tap()

        app.buttons["addExerciseButton"].tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("deadlift")
        app.buttons["exercise-deadlift"].firstMatch.tap()

        let current = app.buttons["currentExerciseName"]
        XCTAssertTrue(current.waitForExistence(timeout: 5))
        XCTAssertEqual(current.label, "Deadlift")
        let bench = app.buttons.matching(identifier: "exerciseRow").firstMatch
        XCTAssertEqual(bench.label, "Bench Press")
        XCTAssertEqual(bench.value as? String, "45 × 8 · 45 × 8")

        // Tapping it switches back and shows its sets as rows.
        bench.tap()
        XCTAssertEqual(current.label, "Bench Press")
        XCTAssertEqual(app.buttons.matching(identifier: "setRow").count, 2)
    }

    /// Natural language arrives in a later build, so the mic explains itself:
    /// either that voice logging is coming, or that it needs Apple Intelligence.
    @MainActor
    func testMicExplainsWhyVoiceLoggingIsUnavailable() throws {
        let app = launchAndAdd(search: "squat", pick: "back-squat")

        app.buttons["micButton"].tap()
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        let titles = ["Voice logging is on the way", "Needs Apple Intelligence"]
        XCTAssertTrue(titles.contains(alert.label), "unexpected alert: \(alert.label)")
        alert.buttons.firstMatch.tap()
        XCTAssertTrue(alert.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["logSetButton"].isHittable)
    }
}
