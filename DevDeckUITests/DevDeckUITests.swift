import XCTest

final class DevDeckUITests: XCTestCase {
    @MainActor
    func testAppLaunches() throws {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 5) || app.state == .runningForeground)
    }
}
