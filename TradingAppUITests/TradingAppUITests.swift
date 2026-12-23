import XCTest

final class TradingAppUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testLaunchOpenStockBuyOneShareAndVerifyInPortfolio() {
        let app = XCUIApplication()
        app.launchArguments = ["-inMemoryPersistence", "-skipOnboarding"]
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
        XCTAssertTrue(scrollToEmptyPositions(in: app))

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

    func testStartOverResetsPortfolioToTheChosenBalance() {
        let app = launchApp()

        // Buy one share of AAPL so there's something to erase.
        app.cells["watchlist_cell_AAPL"].tap()
        let buyButton = app.buttons["stock_detail_buy_button"]
        XCTAssertTrue(buyButton.waitForExistence(timeout: 5))
        buyButton.tap()
        let keyOne = app.buttons["keypad_key_1"]
        XCTAssertTrue(keyOne.waitForExistence(timeout: 5))
        keyOne.tap()
        app.buttons["trade_hold_confirm_button"].press(forDuration: 0.85)
        let doneButton = app.buttons["trade_done_button"]
        XCTAssertTrue(doneButton.waitForExistence(timeout: 5))
        doneButton.tap()

        app.tabBars.buttons["Portfolio"].tap()
        let position = app.cells["portfolio_position_AAPL"]
        for _ in 0..<3 where !position.exists {
            app.collectionViews.firstMatch.swipeUp()
        }
        XCTAssertTrue(position.waitForExistence(timeout: 5))

        let settings = app.buttons["portfolio_practice_account_button"]
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        XCTAssertEqual(settings.label, "Practice account settings")
        settings.tap()

        XCTAssertTrue(app.staticTexts["practice_account_title"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["practice_account_current_balance"].label, "Starting balance, $10,000.00")
        let tenThousand = app.buttons["practice_account_option_10000"]
        XCTAssertTrue(tenThousand.isSelected, "The current starting balance is preselected")

        let oneThousand = app.buttons["practice_account_option_1000"]
        XCTAssertEqual(oneThousand.label, "1,000 dollars")
        oneThousand.tap()
        XCTAssertTrue(oneThousand.isSelected)
        XCTAssertFalse(tenThousand.isSelected)

        // An accidental tap must not reset: the sheet stays open and nothing changes.
        let startOver = app.buttons["practice_account_start_over_button"]
        startOver.tap()
        XCTAssertTrue(app.staticTexts["practice_account_title"].exists)

        startOver.press(forDuration: 1.0)
        XCTAssertTrue(app.staticTexts["practice_account_title"].waitForNonExistence(timeout: 5))

        let total = app.staticTexts["portfolio_total_value"]
        XCTAssertTrue(total.waitForExistence(timeout: 5))
        // The total's VoiceOver label is the whole summary line: $1,000.00 total, 0.00% return.
        let freshSummary = "Portfolio total value $1,000.00, total return $0.00 (0.00%), cash $1,000.00"
        let showsNewBalance = NSPredicate(format: "label == %@", freshSummary)
        wait(for: [expectation(for: showsNewBalance, evaluatedWith: total)], timeout: 5)
        XCTAssertFalse(app.cells["portfolio_position_AAPL"].exists, "The bought position is gone")
        XCTAssertTrue(scrollToEmptyPositions(in: app))
        XCTAssertEqual(app.images["portfolio_allocation_bar"].value as? String, "Cash 100 percent")
    }

    func testSellingShowsWhatTheSaleMadeOrLost() {
        let app = launchApp()
        app.cells["watchlist_cell_AAPL"].tap()

        // Buy one share, then sell it from the same screen.
        let buyButton = app.buttons["stock_detail_buy_button"]
        XCTAssertTrue(buyButton.waitForExistence(timeout: 5))
        buyButton.tap()
        completeOneShareTrade(in: app)

        let sellButton = app.buttons["stock_detail_sell_button"]
        wait(for: [expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: sellButton)], timeout: 5)
        sellButton.tap()
        completeOneShareTrade(in: app)

        app.tabBars.buttons["Portfolio"].tap()

        // The simulated price may or may not have moved, so any of the three results is right.
        let realizedTotal = app.staticTexts["portfolio_realized_total"]
        XCTAssertTrue(realizedTotal.waitForExistence(timeout: 5))
        XCTAssertTrue(realizedTotal.label.hasPrefix("Realized from sales, "), realizedTotal.label)
        XCTAssertFalse(realizedTotal.label.contains("no sales yet"), realizedTotal.label)

        let sellRow = app.cells.matching(NSPredicate(format: "label BEGINSWITH %@", "Sold 1 share of AAPL")).firstMatch
        for _ in 0..<4 where !sellRow.exists {
            app.collectionViews.firstMatch.swipeUp()
        }
        XCTAssertTrue(sellRow.waitForExistence(timeout: 5))
        let showsResult = ["Made $", "Lost $", "Broke even"].contains { sellRow.label.contains($0) }
        XCTAssertTrue(showsResult, sellRow.label)
    }

    func testBuyingByDollarAmountMakesAFractionalPosition() {
        let app = launchApp()
        app.cells["watchlist_cell_AAPL"].tap()
        let buyButton = app.buttons["stock_detail_buy_button"]
        XCTAssertTrue(buyButton.waitForExistence(timeout: 5))
        buyButton.tap()

        let entryMode = app.segmentedControls["trade_entry_mode_control"]
        XCTAssertTrue(entryMode.waitForExistence(timeout: 5))
        XCTAssertTrue(entryMode.buttons["Shares"].isSelected, "Shares is the default")
        entryMode.buttons["Amount"].tap()
        for key in ["5", "0"] {
            app.buttons["keypad_key_\(key)"].tap()
        }

        let amount = app.staticTexts["trade_quantity_label"]
        XCTAssertEqual(amount.label, "50 dollars", "VoiceOver reads the amount as words")
        let estimate = app.staticTexts["trade_amount_estimate_label"]
        XCTAssertTrue(estimate.waitForExistence(timeout: 5))
        XCTAssertTrue(estimate.label.hasPrefix("About 0."), estimate.label)
        XCTAssertFalse(estimate.label.contains("≈"), "No bare symbol for VoiceOver")

        // The explainer stacks over the sheet and leaves the typed amount alone.
        app.buttons["info_fractional_shares"].tap()
        let title = app.staticTexts["glossary_title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertEqual(title.label, "Fractional shares")
        app.buttons["glossary_done_button"].tap()
        XCTAssertTrue(title.waitForNonExistence(timeout: 5))
        XCTAssertEqual(amount.label, "50 dollars")
        XCTAssertTrue(entryMode.buttons["Amount"].isSelected)

        // Limit orders are share-only.
        app.buttons["Limit"].tap()
        XCTAssertTrue(app.staticTexts["trade_entry_mode_note"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["trade_entry_mode_note"].label, "Limit orders use shares.")
        XCTAssertFalse(entryMode.exists)
        app.buttons["Market"].tap()
        XCTAssertTrue(entryMode.waitForExistence(timeout: 5))
        entryMode.buttons["Amount"].tap()
        for key in ["5", "0"] {
            app.buttons["keypad_key_\(key)"].tap()
        }
        XCTAssertEqual(amount.label, "50 dollars")

        app.buttons["trade_hold_confirm_button"].press(forDuration: 0.85)
        let doneButton = app.buttons["trade_done_button"]
        XCTAssertTrue(doneButton.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "You asked for $50.00")).firstMatch.exists
            || app.staticTexts["Total $50.00"].exists, "The receipt explains any leftover")
        doneButton.tap()

        app.tabBars.buttons["Portfolio"].tap()
        let position = app.cells["portfolio_position_AAPL"]
        for _ in 0..<3 where !position.exists {
            app.collectionViews.firstMatch.swipeUp()
        }
        XCTAssertTrue(position.waitForExistence(timeout: 5))
        let fractional = NSPredicate(format: "label MATCHES %@", "AAPL, 0\\.\\d+ shares, .*")
        XCTAssertTrue(fractional.evaluate(with: position), position.label)
    }

    func testWelcomePagesThroughToStartAndStaysDismissedAfterRelaunch() {
        let app = launchWelcome()

        let practiceBody = app.staticTexts["onboarding_page_0_body"]
        XCTAssertTrue(practiceBody.waitForExistence(timeout: 5))
        XCTAssertEqual(practiceBody.label, "You have $10,000.00 of practice cash. It's not real money, so nothing real is at stake.")
        XCTAssertEqual(app.staticTexts["onboarding_page_0_title"].label, "Practice with pretend money")
        XCTAssertEqual(app.pageIndicators["onboarding_page_control"].value as? String, "Page 1 of 3")
        XCTAssertTrue(app.buttons["onboarding_skip"].isHittable)

        let next = app.buttons["onboarding_next"]
        next.tap()
        let tradeTitle = app.staticTexts["onboarding_page_1_title"]
        XCTAssertTrue(tradeTitle.waitForExistence(timeout: 5))
        XCTAssertEqual(tradeTitle.label, "How a trade works")
        XCTAssertTrue(app.descendants(matching: .any)["onboarding_page_1_step_4"].exists)
        XCTAssertTrue(app.buttons["onboarding_skip"].isHittable, "Skip is on every page")

        next.tap()
        let infoTitle = app.staticTexts["onboarding_page_2_title"]
        XCTAssertTrue(infoTitle.waitForExistence(timeout: 5))
        XCTAssertEqual(infoTitle.label, "Stuck on a word? Tap the info button.")
        XCTAssertEqual(app.pageIndicators["onboarding_page_control"].value as? String, "Page 3 of 3")

        let start = app.buttons["onboarding_start"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        XCTAssertEqual(start.label, "Start Practicing")
        start.tap()

        XCTAssertTrue(app.otherElements["onboarding_screen"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.cells["watchlist_cell_AAPL"].waitForExistence(timeout: 5))

        // Relaunch without forcing it: the welcome is remembered as seen.
        app.terminate()
        app.launchArguments = ["-inMemoryPersistence"]
        app.launch()
        XCTAssertTrue(app.cells["watchlist_cell_AAPL"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.otherElements["onboarding_screen"].exists)
    }

    func testSkipClosesTheWelcomeFromTheMiddlePage() {
        let app = launchWelcome()
        let next = app.buttons["onboarding_next"]
        XCTAssertTrue(next.waitForExistence(timeout: 5))
        next.tap()
        XCTAssertTrue(app.staticTexts["onboarding_page_1_title"].waitForExistence(timeout: 5))

        app.buttons["onboarding_skip"].tap()
        XCTAssertTrue(app.otherElements["onboarding_screen"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.cells["watchlist_cell_AAPL"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.cells["watchlist_cell_AAPL"].isHittable)
    }

    /// The empty-positions callout sits below the summary and diversification cards, so on
    /// shorter screens it starts off screen. Scrolls until it's loaded (at most three swipes).
    private func scrollToEmptyPositions(in app: XCUIApplication) -> Bool {
        let callout = app.staticTexts["No open positions"]
        for _ in 0..<3 where !callout.waitForExistence(timeout: 2) {
            app.collectionViews.firstMatch.swipeUp()
        }
        return callout.waitForExistence(timeout: 5)
    }

    /// Enters 1 share on the open Trade sheet, holds to confirm and closes the receipt.
    private func completeOneShareTrade(in app: XCUIApplication) {
        let keyOne = app.buttons["keypad_key_1"]
        XCTAssertTrue(keyOne.waitForExistence(timeout: 5))
        keyOne.tap()
        app.buttons["trade_hold_confirm_button"].press(forDuration: 0.85)
        let doneButton = app.buttons["trade_done_button"]
        XCTAssertTrue(doneButton.waitForExistence(timeout: 5))
        doneButton.tap()
        XCTAssertTrue(doneButton.waitForNonExistence(timeout: 5))
    }

    /// Clears the saved "seen" flag so the welcome shows whatever state the simulator is in.
    private func launchWelcome() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-inMemoryPersistence", "-resetOnboarding"]
        app.launch()
        XCTAssertTrue(app.otherElements["onboarding_screen"].waitForExistence(timeout: 5))
        return app
    }

    private func launchApp() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-inMemoryPersistence", "-skipOnboarding"]
        app.launch()
        XCTAssertTrue(app.cells["watchlist_cell_AAPL"].waitForExistence(timeout: 5))
        return app
    }
}
