import XCTest

/// The Calendar tab over sample workouts from the last few days.
final class CalendarTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func launchCalendar() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-sample-data"]
        app.launch()
        app.tabBars.buttons["Calendar"].tap()
        XCTAssertTrue(app.staticTexts["calendarMonth"].waitForExistence(timeout: 5))
        return app
    }

    /// The cell for the day `daysAgo` before today, going back a month first
    /// when that day falls in the previous month and isn't showing yet.
    @MainActor
    private func dayCell(_ app: XCUIApplication, daysAgo: Int) -> XCUIElement {
        let calendar = Calendar.current
        let date = calendar.date(byAdding: .day, value: -daysAgo, to: calendar.startOfDay(for: .now))!
        let id = "day-\(date.formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day()))"
        let cell = app.buttons[id]
        if !cell.exists && !calendar.isDate(date, equalTo: .now, toGranularity: .month) {
            app.buttons["Previous Month"].tap()
        }
        XCTAssertTrue(cell.waitForExistence(timeout: 5), "missing \(id)")
        return cell
    }

    @MainActor
    func testDayRingNamesItsWorkoutsAndOpensTheDay() throws {
        let app = launchCalendar()

        // Two days ago holds Pull and a workout without a template.
        let cell = dayCell(app, daysAgo: 2)
        XCTAssertTrue(cell.label.hasSuffix("2 workouts: Pull and Workout"), "unexpected label: \(cell.label)")
        cell.tap()

        let pull = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Pull'")).firstMatch
        XCTAssertTrue(pull.waitForExistence(timeout: 5))
        pull.tap()

        // It opens read-only: every exercise with its sets, and no pad.
        let edit = app.buttons["editWorkoutButton"]
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Deadlift"].exists)
        XCTAssertTrue(app.staticTexts["Barbell Row"].exists)
        XCTAssertFalse(app.otherElements["pad"].exists)

        // Edit brings up logging; an earlier day's workout is never live.
        edit.tap()
        let current = app.buttons["currentExerciseName"]
        XCTAssertTrue(current.waitForExistence(timeout: 5))
        XCTAssertEqual(current.label, "Deadlift")
        XCTAssertTrue(app.otherElements["pad"].exists)
        XCTAssertFalse(app.buttons["endWorkoutButton"].exists)

        // Done goes back to reading.
        app.buttons["doneEditingButton"].tap()
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
        XCTAssertFalse(app.otherElements["pad"].exists)
    }

    @MainActor
    func testTappingTodaySwitchesToTheTodayTab() throws {
        let app = launchCalendar()

        dayCell(app, daysAgo: 0).tap()

        XCTAssertTrue(app.buttons["addMovementButton"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.tabBars.buttons["Today"].isSelected)
    }

    @MainActor
    func testLoggingIntoAnEmptyEarlierDayAddsAWorkoutThere() throws {
        let app = launchCalendar()

        // Three days ago has no workouts in the sample data.
        let cell = dayCell(app, daysAgo: 3)
        XCTAssertFalse(cell.label.contains("workout"))
        cell.tap()

        app.buttons["addMovementButton"].tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("bench press")
        app.buttons["exercise-bench-press"].firstMatch.tap()
        app.buttons["logSetButton"].tap()
        XCTAssertTrue(app.buttons["setRow"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["endWorkoutButton"].exists)

        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Workouts"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(dayCell(app, daysAgo: 3).label.hasSuffix("1 workout: Workout"))
    }

    @MainActor
    func testDaysAndMonthsAfterTodayAreOutOfReach() throws {
        let app = launchCalendar()
        let month = app.staticTexts["calendarMonth"]
        let current = month.label
        // The tab bar has its own Today button; the header's sits above it.
        let headerToday = {
            app.buttons.matching(NSPredicate(format: "label == 'Today'")).allElementsBoundByIndex
                .filter { $0.frame.maxY < app.tabBars.firstMatch.frame.minY }
        }

        // No workouts can exist after today, so neither the next month nor tomorrow opens.
        let calendar = Calendar.current
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: .now))!
        if calendar.isDate(tomorrow, equalTo: .now, toGranularity: .month) {
            let id = "day-\(tomorrow.formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day()))"
            XCTAssertFalse(app.buttons[id].isEnabled)
        }
        XCTAssertFalse(app.buttons["Next Month"].isEnabled)
        app.swipeLeft()
        XCTAssertEqual(month.label, current)
        XCTAssertEqual(headerToday().count, 0)

        // Going back a month, by chevron or swipe, offers the header's Today button home.
        app.buttons["Previous Month"].tap()
        XCTAssertNotEqual(month.label, current)
        let previous = month.label
        XCTAssertEqual(headerToday().count, 1)
        XCTAssertTrue(app.buttons["Next Month"].isEnabled)
        app.swipeLeft()
        XCTAssertEqual(month.label, current)
        app.swipeRight()
        XCTAssertEqual(month.label, previous)
        headerToday()[0].tap()
        XCTAssertEqual(month.label, current)
        XCTAssertEqual(headerToday().count, 0)
    }
}
