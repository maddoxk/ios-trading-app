import XCTest

final class TradingAppUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testLaunchOpenStockBuyOneShareAndVerifyInPortfolio() {
        let app = XCUIApplication()
        app.launchArguments = ["-inMemoryPersistence"]
        app.launch()

        let appleCell = app.cells["watchlist_cell_AAPL"]
        XCTAssertTrue(appleCell.waitForExistence(timeout: 5))
        appleCell.tap()

        XCTAssertTrue(app.otherElements["stock_detail_candlestick_chart"].waitForExistence(timeout: 5))

        let buyButton = app.buttons["stock_detail_buy_button"]
        XCTAssertTrue(buyButton.waitForExistence(timeout: 5))
        buyButton.tap()

        let keyOne = app.buttons["keypad_key_1"]
        XCTAssertTrue(keyOne.waitForExistence(timeout: 5))
        keyOne.tap()

        let quantityLabel = app.staticTexts["trade_quantity_label"]
        XCTAssertEqual(quantityLabel.label, "1")

        let confirmButton = app.buttons["trade_hold_confirm_button"]
        XCTAssertTrue(confirmButton.exists)
        confirmButton.press(forDuration: 0.85)

        let doneButton = app.buttons["trade_done_button"]
        XCTAssertTrue(doneButton.waitForExistence(timeout: 5))
        doneButton.tap()

        let portfolioTab = app.tabBars.buttons["Portfolio"]
        XCTAssertTrue(portfolioTab.waitForExistence(timeout: 5))
        portfolioTab.tap()

        let portfolioPosition = app.cells["portfolio_position_AAPL"]
        XCTAssertTrue(portfolioPosition.waitForExistence(timeout: 5))
    }
}
