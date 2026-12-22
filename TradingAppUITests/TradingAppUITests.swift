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

        // The diversification card sits above positions and shows the new Technology slice.
        XCTAssertTrue(app.descendants(matching: .any)["portfolio_allocation_row_Technology"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["portfolio_allocation_row_Cash"].exists)

        // Positions now start below the card, so scroll until the row is on screen.
        let portfolioPosition = app.cells["portfolio_position_AAPL"]
        for _ in 0..<3 where !portfolioPosition.exists {
            app.collectionViews.firstMatch.swipeUp()
        }
        XCTAssertTrue(portfolioPosition.waitForExistence(timeout: 5))
    }

    func testEveryStoryboardScreenOpens() {
        let app = launchApp()

        app.buttons["watchlist_add_button"].tap()
        XCTAssertTrue(app.cells["universe_cell_AAPL"].waitForExistence(timeout: 5))

        app.terminate()
        app.launch()
        app.tabBars.buttons["Portfolio"].tap()
        let allocationBar = app.images["portfolio_allocation_bar"]
        XCTAssertTrue(allocationBar.waitForExistence(timeout: 5))
        XCTAssertEqual(allocationBar.value as? String, "Cash 100 percent")
        XCTAssertTrue(app.staticTexts["portfolio_allocation_insight"].label.hasPrefix("You're all in cash"))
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

    func testExplainerStacksOnTradeSheetAndKeepsKeypadState() {
        let app = launchApp()
        app.cells["watchlist_cell_AAPL"].tap()

        let chartInfo = app.buttons["info_candlestick"]
        XCTAssertTrue(chartInfo.waitForExistence(timeout: 5))
        XCTAssertEqual(chartInfo.label, "What is a candlestick chart?")
        chartInfo.tap()
        XCTAssertTrue(app.staticTexts["glossary_title"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["glossary_title"].label, "Candlestick chart")
        app.buttons["glossary_done_button"].tap()
        XCTAssertTrue(app.staticTexts["glossary_title"].waitForNonExistence(timeout: 5))

        app.buttons["stock_detail_buy_button"].tap()
        let keyOne = app.buttons["keypad_key_1"]
        XCTAssertTrue(keyOne.waitForExistence(timeout: 5))
        keyOne.tap()
        app.buttons["Limit"].tap()

        for key in ["info_order_type", "info_estimated_total", "info_buying_power"] {
            let info = app.buttons[key]
            XCTAssertTrue(info.waitForExistence(timeout: 5), key)
            info.tap()
            let title = app.staticTexts["glossary_title"]
            XCTAssertTrue(title.waitForExistence(timeout: 5), key)
            app.buttons["glossary_done_button"].tap()
            XCTAssertTrue(title.waitForNonExistence(timeout: 5), key)
        }

        // The trade form underneath is untouched: same quantity, still limit, still confirmable.
        XCTAssertEqual(app.staticTexts["trade_quantity_label"].label, "1")
        XCTAssertTrue(app.descendants(matching: .any)["trade_limit_price_field_row"].exists)
        XCTAssertTrue(app.buttons["trade_hold_confirm_button"].isHittable)

        app.buttons["trade_cancel_button"].tap()
        app.tabBars.buttons["Portfolio"].tap()
        for key in ["info_portfolio_value", "info_total_return", "info_cash_and_buying_power", "info_diversification", "info_position_gain_loss"] {
            XCTAssertTrue(app.buttons[key].waitForExistence(timeout: 5), key)
        }
        app.buttons["info_cash_and_buying_power"].tap()
        XCTAssertEqual(app.staticTexts["glossary_title"].label, "Cash and buying power")
        app.buttons["glossary_done_button"].tap()
    }

    private func launchApp() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-inMemoryPersistence"]
        app.launch()
        XCTAssertTrue(app.cells["watchlist_cell_AAPL"].waitForExistence(timeout: 5))
        return app
    }
}
