import XCTest

/// The Templates tab and taking a template off a workout.
final class TemplatesTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func launch(sampleData: Bool) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = sampleData ? ["-ui-testing", "-sample-data"] : ["-ui-testing"]
        app.launch()
        return app
    }

    @MainActor
    private func addExercise(_ app: XCUIApplication, search query: String, pick exerciseID: String) {
        app.buttons["templateAddExerciseButton"].tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText(query)
        app.buttons["exercise-\(exerciseID)"].firstMatch.tap()
    }

    /// A new template saves with its exercises in order, then starts from Today.
    @MainActor
    func testCreatingATemplateAndStartingIt() throws {
        let app = launch(sampleData: false)
        app.tabBars.buttons["Templates"].tap()

        app.buttons["emptyNewTemplateButton"].tap()
        let save = app.buttons["saveTemplateButton"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        XCTAssertFalse(save.isEnabled, "a template needs a name")
        app.textFields["templateNameField"].typeText("Upper")
        addExercise(app, search: "bench press", pick: "bench-press")
        addExercise(app, search: "barbell row", pick: "barbell-row")
        XCTAssertEqual(app.staticTexts.matching(identifier: "templateExercise").count, 2)
        save.tap()

        XCTAssertTrue(app.buttons["template-Upper"].waitForExistence(timeout: 5))

        app.tabBars.buttons["Today"].tap()
        app.buttons["startTemplateButton"].tap()
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Upper'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        let current = app.buttons["currentExerciseName"]
        XCTAssertTrue(current.waitForExistence(timeout: 5))
        XCTAssertEqual(current.label, "Bench Press")
        XCTAssertEqual(app.buttons.matching(identifier: "exerciseRow").firstMatch.label, "Barbell Row")
    }

    /// Renaming saves; deleting hides the template but its past workouts
    /// keep their name.
    @MainActor
    func testRenamingAndDeletingATemplate() throws {
        let app = launch(sampleData: true)
        app.tabBars.buttons["Templates"].tap()

        app.buttons["template-Push"].tap()
        let name = app.textFields["templateNameField"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText(" Day")
        app.buttons["saveTemplateButton"].tap()
        let renamed = app.buttons["template-Push Day"]
        XCTAssertTrue(renamed.waitForExistence(timeout: 5))

        renamed.tap()
        app.buttons["Delete Template"].tap()
        app.sheets.buttons["Delete Template"].firstMatch.tap()
        XCTAssertTrue(app.buttons["template-Pull"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["template-Push Day"].exists)

        // Yesterday's Push workout keeps the template's last name.
        app.tabBars.buttons["Calendar"].tap()
        let calendar = Calendar.current
        let yesterday = calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: .now))!
        let cell = app.buttons["day-\(yesterday.formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day()))"]
        if !cell.exists { app.buttons["Previous Month"].tap() }
        XCTAssertTrue(cell.waitForExistence(timeout: 5))
        XCTAssertTrue(cell.label.hasSuffix("1 workout: Push Day"), "unexpected label: \(cell.label)")
    }

    /// Taking the template off a live workout turns it plain and drops the
    /// exercises that have no sets.
    @MainActor
    func testRemovingTheTemplateFromAWorkout() throws {
        let app = launch(sampleData: true)
        app.buttons["startTemplateButton"].tap()
        let legs = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Legs'")).firstMatch
        XCTAssertTrue(legs.waitForExistence(timeout: 5))
        legs.tap()
        let current = app.buttons["currentExerciseName"]
        XCTAssertTrue(current.waitForExistence(timeout: 5))
        XCTAssertEqual(current.label, "Back Squat")
        XCTAssertTrue(app.navigationBars["Legs"].exists)

        app.buttons["logSetButton"].tap()
        XCTAssertTrue(app.buttons.matching(identifier: "setRow").firstMatch.waitForExistence(timeout: 5))
        app.buttons["More"].tap()
        app.buttons["Remove Template"].tap()
        app.sheets.buttons["Remove Template"].firstMatch.tap()

        XCTAssertTrue(app.navigationBars["Workout"].waitForExistence(timeout: 5))
        XCTAssertEqual(current.label, "Back Squat")
        XCTAssertFalse(app.buttons.matching(identifier: "exerciseRow").firstMatch.exists)
    }
}
