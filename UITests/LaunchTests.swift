import XCTest

final class LaunchTests: XCTestCase {
    @MainActor
    func testLaunchShowsFourTabs() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()

        let tabBar = app.tabBars.firstMatch
        XCTAssertTrue(tabBar.waitForExistence(timeout: 5))
        for title in ["Today", "Calendar", "Templates", "Settings"] {
            XCTAssertTrue(tabBar.buttons[title].exists, "missing tab \(title)")
        }
    }
}
