import XCTest

final class TradingAppUITests: XCTestCase {
    func testLaunchShowsWatchlistAndPortfolioTabs() {
        let app = XCUIApplication()
        app.launch()

        XCTAssertTrue(app.tabBars.buttons["Watchlist"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.tabBars.buttons["Portfolio"].exists)
    }
}
