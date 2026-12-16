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

    func testEveryStoryboardScreenOpens() {
        let app = launchApp()

        app.buttons["watchlist_add_button"].tap()
        XCTAssertTrue(app.cells["universe_cell_AAPL"].waitForExistence(timeout: 5))

        app.terminate()
        app.launch()
        app.tabBars.buttons["Portfolio"].tap()
        XCTAssertTrue(app.staticTexts["No open positions"].waitForExistence(timeout: 5))

        app.tabBars.buttons["Watchlist"].tap()
        app.cells["watchlist_cell_AAPL"].tap()
        XCTAssertTrue(app.otherElements["stock_detail_candlestick_chart"].waitForExistence(timeout: 5))

        app.buttons["stock_detail_alert_button"].tap()
        XCTAssertTrue(app.buttons["keypad_key_1"].waitForExistence(timeout: 5))
        app.buttons["alert_cancel_button"].tap()

        let buy = app.buttons["stock_detail_buy_button"]
        XCTAssertTrue(buy.waitForExistence(timeout: 5))
        buy.tap()
        XCTAssertTrue(app.buttons["trade_hold_confirm_button"].waitForExistence(timeout: 5))

        let limitRow = app.descendants(matching: .any)["trade_limit_price_field_row"]
        XCTAssertFalse(limitRow.exists)
        app.buttons["Limit"].tap()
        XCTAssertTrue(limitRow.waitForExistence(timeout: 5))
    }

    func testPriceAlertShowsTheTypedPrice() {
        let app = launchApp()
        app.cells["watchlist_cell_AAPL"].tap()
        let alertButton = app.buttons["stock_detail_alert_button"]
        XCTAssertTrue(alertButton.waitForExistence(timeout: 5))
        alertButton.tap()

        XCTAssertTrue(app.buttons["keypad_key_1"].waitForExistence(timeout: 5))
        for key in ["1", "9", "5"] {
            app.buttons["keypad_key_\(key)"].tap()
        }

        let price = app.staticTexts["alert_target_price_label"]
        XCTAssertTrue(price.exists)
        XCTAssertEqual(price.label, "$195")
        XCTAssertGreaterThanOrEqual(price.frame.height, 16, "typed price is squashed")
        XCTAssertTrue(price.isHittable, "typed price is not visible")
    }

    private func launchApp() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-inMemoryPersistence"]
        app.launch()
        XCTAssertTrue(app.cells["watchlist_cell_AAPL"].waitForExistence(timeout: 5))
        return app
    }
}
