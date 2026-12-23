import UIKit
import XCTest
@testable import TradingApp

final class GlossaryTests: XCTestCase {

    // MARK: - Catalog

    func testEveryKeyHasACompleteEntry() {
        for key in GlossaryKey.allCases {
            let term = Glossary.term(key)
            XCTAssertEqual(term.key, key)
            XCTAssertFalse(term.title.trimmingCharacters(in: .whitespaces).isEmpty, "\(key) title")
            XCTAssertFalse(term.definition.trimmingCharacters(in: .whitespaces).isEmpty, "\(key) definition")
            XCTAssertFalse(term.fallbackExample.trimmingCharacters(in: .whitespaces).isEmpty, "\(key) fallback")
            XCTAssertFalse(term.example(context: .empty).isEmpty, "\(key) example with no data")
            XCTAssertEqual(term.example(context: .empty), term.fallbackExample)
        }
        XCTAssertEqual(Glossary.allTerms.count, GlossaryKey.allCases.count)
    }

    func testAccessibilityLabelsAndIdentifiers() {
        XCTAssertEqual(Glossary.term(.buyingPower).accessibilityLabel, "What is buying power?")
        XCTAssertEqual(GlossaryKey.buyingPower.accessibilityIdentifier, "info_buying_power")
        let identifiers = Set(GlossaryKey.allCases.map(\.accessibilityIdentifier))
        XCTAssertEqual(identifiers.count, GlossaryKey.allCases.count, "Identifiers must be unique")
        for key in GlossaryKey.allCases {
            XCTAssertTrue(Glossary.term(key).accessibilityLabel.hasPrefix("What is "))
            XCTAssertTrue(Glossary.term(key).accessibilityLabel.hasSuffix("?"))
        }
    }

    func testCopyStaysDescriptive() {
        // Explainers describe; they never advise or promise returns. Same normalized matcher
        // as the About card copy, so "guaranteed" or "you\nshould" can't slip through.
        for term in Glossary.allTerms {
            let text = [term.title, term.spokenName, term.definition, term.fallbackExample].joined(separator: " ")
            XCTAssertEqual(CopyGuard.violations(in: text), [], "\(term.key)")
        }
    }

    /// Representative accounts: up, down and flat, buying and selling, market and limit,
    /// whole and fractional shares, and a sale history that made, lost or broke even.
    private static let sampleContexts: [(name: String, context: GlossaryExampleContext)] = [
        ("gain", GlossaryExampleContext(
            symbol: "AAPL", side: .buy, cash: 2_340, equity: 10_500, startingCash: 10_000,
            shares: 3, avgCost: Decimal(string: "182.10")!, lastPrice: 200, dayReferencePrice: 196, realizedTotal: 40, amount: 25,
            equalWeight: EqualWeightReference(value: 10_310, symbolCount: 14)
        )),
        ("loss", GlossaryExampleContext(
            symbol: "TSLA", side: .sell, cash: 1_000, equity: 9_400, startingCash: 10_000,
            shares: Decimal(string: "0.5")!, avgCost: 250, lastPrice: 210, limitPrice: 220,
            dayReferencePrice: Decimal(string: "214.5")!, realizedTotal: Decimal(string: "-12.50")!,
            equalWeight: EqualWeightReference(value: Decimal(string: "9871.42")!, symbolCount: 13)
        )),
        ("zero", GlossaryExampleContext(
            symbol: "MSFT", side: .buy, cash: 10_000, equity: 10_000, startingCash: 10_000,
            shares: 2, avgCost: 400, lastPrice: 400, limitPrice: 390, dayReferencePrice: 400, realizedTotal: 0,
            equalWeight: EqualWeightReference(value: 10_000, symbolCount: 1)
        ))
    ]

    func testExamplesBuiltFromTheUsersNumbersStayDescriptive() {
        var liveKeys = Set<GlossaryKey>()
        for (name, context) in Self.sampleContexts {
            for term in Glossary.allTerms {
                let example = term.example(context: context)
                if example != term.fallbackExample { liveKeys.insert(term.key) }
                XCTAssertEqual(CopyGuard.violations(in: example), [], "\(term.key) with \(name): \(example)")
            }
        }
        // Every term with a live example was actually built from the samples, so none is skipped.
        XCTAssertEqual(liveKeys, Set(GlossaryKey.allCases).subtracting([.candlestick, .diversification, .volatility]))
    }

    func testCashCopyIsHonestAboutNoMargin() {
        XCTAssertTrue(Glossary.term(.cashAndBuyingPower).definition.contains("same"))
        XCTAssertTrue(Glossary.term(.buyingPower).definition.contains("margin"))
    }

    // MARK: - Live examples

    func testBuyingPowerUsesLiveCash() {
        let context = GlossaryExampleContext(cash: Decimal(string: "2340")!)
        XCTAssertEqual(
            Glossary.term(.buyingPower).example(context: context),
            "You have $2,340.00 you can spend on stock right now."
        )
        XCTAssertEqual(
            Glossary.term(.cashAndBuyingPower).example(context: context),
            "Both rows show $2,340.00 today."
        )
    }

    func testAverageCostWithPositionAndFallbackWithoutOne() {
        let owned = GlossaryExampleContext(symbol: "AAPL", shares: Decimal(3), avgCost: Decimal(string: "182.10")!)
        XCTAssertEqual(
            Glossary.term(.averageCost).example(context: owned),
            "You own 3 shares of AAPL at an average of $182.10 each, so the shares you own now cost $546.30 in total."
        )

        // After buying 10 at $100 and selling 5, avg cost stays $100: describe the 5 still held,
        // not what was originally paid ($1,000).
        let afterPartialSell = GlossaryExampleContext(symbol: "AAPL", shares: Decimal(5), avgCost: Decimal(100))
        let partial = Glossary.term(.averageCost).example(context: afterPartialSell)
        XCTAssertEqual(
            partial,
            "You own 5 shares of AAPL at an average of $100.00 each, so the shares you own now cost $500.00 in total."
        )
        XCTAssertFalse(partial.contains("paid"), "Must not claim a lifetime amount paid")

        let noPosition = GlossaryExampleContext(symbol: "AAPL", shares: .zero, avgCost: nil)
        XCTAssertEqual(Glossary.term(.averageCost).example(context: noPosition), Glossary.term(.averageCost).fallbackExample)
    }

    func testOrderTypeExampleForBuyAndSell() {
        let buy = GlossaryExampleContext(symbol: "AAPL", side: .buy, lastPrice: Decimal(200))
        XCTAssertEqual(
            Glossary.term(.orderType).example(context: buy),
            "AAPL is $200.00 right now. A market buy fills at about that price. A limit buy at $190.00 waits until the price drops to $190.00 or lower."
        )

        let sell = GlossaryExampleContext(symbol: "AAPL", side: .sell, lastPrice: Decimal(200), limitPrice: Decimal(215))
        XCTAssertEqual(
            Glossary.term(.orderType).example(context: sell),
            "AAPL is $200.00 right now. A market sell fills at about that price. A limit sell at $215.00 waits until the price rises to $215.00 or higher."
        )
    }

    func testEstimatedTotalForLimitOrdersAndMissingShares() {
        let limit = GlossaryExampleContext(side: .buy, shares: Decimal(5), lastPrice: Decimal(200), limitPrice: Decimal(180))
        XCTAssertEqual(
            Glossary.term(.estimatedTotal).example(context: limit),
            "5 shares at your $180.00 limit is $900.00. A limit order only fills at your price or better, so the order will cost at most this."
        )
        let sellLimit = GlossaryExampleContext(side: .sell, shares: Decimal(2), lastPrice: Decimal(200), limitPrice: Decimal(210))
        XCTAssertEqual(
            Glossary.term(.estimatedTotal).example(context: sellLimit),
            "2 shares at your $210.00 limit is $420.00. A limit order only fills at your price or better, so you'll get at least this."
        )
        XCTAssertFalse(Glossary.term(.estimatedTotal).example(context: limit).contains("worth"))
        let noShares = GlossaryExampleContext(lastPrice: Decimal(200))
        XCTAssertEqual(Glossary.term(.estimatedTotal).example(context: noShares), Glossary.term(.estimatedTotal).fallbackExample)
    }

    func testStartingBalanceUsesTheAccountsOwnStartingCash() {
        let term = Glossary.term(.startingBalance)
        XCTAssertEqual(term.title, "Starting balance")
        XCTAssertEqual(term.accessibilityLabel, "What is the starting balance?")
        XCTAssertEqual(GlossaryKey.startingBalance.accessibilityIdentifier, "info_starting_balance")
        XCTAssertEqual(
            term.definition,
            "The practice money your account began with. Your total return is measured from this amount. Starting over lets you pick a new one."
        )
        XCTAssertEqual(
            term.example(context: GlossaryExampleContext(startingCash: Decimal(1_000))),
            "Your account started with $1,000.00. Every gain or loss in your total return is measured from that amount."
        )
        XCTAssertEqual(
            term.example(context: .empty),
            "If you start with $1,000.00 and your portfolio grows to $1,100.00, your total return is +$100.00 (+10.00%)."
        )
    }

    func testPortfolioValueAndTotalReturnLossCase() {
        let context = GlossaryExampleContext(cash: Decimal(2_000), equity: Decimal(9_500), startingCash: Decimal(10_000))
        XCTAssertEqual(
            Glossary.term(.portfolioValue).example(context: context),
            "$2,000.00 in cash plus $7,500.00 in shares is $9,500.00."
        )
        XCTAssertEqual(
            Glossary.term(.totalReturn).example(context: context),
            "You started with $10,000.00 and now have $9,500.00. That's a total return of -$500.00 (-5.00%)."
        )
    }

    func testPositionGainLossUsesLivePrice() {
        let context = GlossaryExampleContext(symbol: "MSFT", shares: Decimal(10), avgCost: Decimal(100), lastPrice: Decimal(110))
        XCTAssertEqual(
            Glossary.term(.positionGainLoss).example(context: context),
            "You own 10 shares of MSFT at an average cost of $100.00. At $110.00 each, that's +$100.00 (+10.00%) so far."
        )
    }

    func testRealizedVsUnrealizedCopyAndLiveExamples() {
        let term = Glossary.term(.realizedVsUnrealized)
        XCTAssertEqual(term.title, "Realized vs. unrealized")
        XCTAssertEqual(term.accessibilityLabel, "What is realized versus unrealized gain or loss?")
        XCTAssertEqual(GlossaryKey.realizedVsUnrealized.accessibilityIdentifier, "info_realized_vs_unrealized")
        XCTAssertEqual(
            term.definition,
            "Realized gain or loss is what you actually made or lost on shares you sold. Unrealized is the gain or loss on shares you still own, and it changes as the price moves."
        )
        XCTAssertEqual(
            term.example(context: .empty),
            "Buy 10 shares at $100.00, then sell 4 at $110.00. You've realized a $40.00 gain. If the price stays at $110.00, the 6 shares you still own show a $60.00 unrealized gain, which keeps changing with the price until you sell."
        )
        let tail = " in total. That's realized, so it won't change as prices move. Shares you still own have an unrealized gain or loss that keeps changing."
        XCTAssertEqual(
            term.example(context: GlossaryExampleContext(realizedTotal: Decimal(string: "-5.1")!)),
            "From the shares you've sold in this practice account, you lost $5.10" + tail
        )
        XCTAssertEqual(
            term.example(context: GlossaryExampleContext(realizedTotal: .zero)),
            "From the shares you've sold in this practice account, you broke even" + tail
        )
    }

    func testTodaysChangeCopyAndLiveExamples() {
        let term = Glossary.term(.todaysChange)
        XCTAssertEqual(term.title, "Today's change")
        XCTAssertEqual(term.accessibilityLabel, "What is today's change?")
        XCTAssertEqual(GlossaryKey.todaysChange.accessibilityIdentifier, "info_todays_change")
        XCTAssertEqual(
            term.definition,
            "How much the shares you own have moved since today's simulated trading day began. Today starts when you open the app or refresh the Watchlist. Shares you bought today count from the price you paid. Cash isn't included. This is different from Total return, which counts everything since you started."
        )
        XCTAssertEqual(
            term.example(context: .empty),
            "You own 10 shares that were $100.00 each when today began. At $102.00 now, today's change is +$20.00 (+2.00%). If you buy 5 more at $102.00, those count from $102.00, so they don't add to today's change until the price moves."
        )

        let up = GlossaryExampleContext(symbol: "AAPL", shares: 3, lastPrice: 200, dayReferencePrice: 196)
        XCTAssertEqual(
            term.example(context: up),
            "Today's change for your 3 shares of AAPL is measured from $196.00 a share. At $200.00 now, that's +$12.00 (+2.04%) today."
        )
        let down = GlossaryExampleContext(symbol: "TSLA", shares: Decimal(string: "0.5")!, lastPrice: 210, dayReferencePrice: Decimal(string: "214.5")!)
        XCTAssertEqual(
            term.example(context: down),
            "Today's change for your 0.5 shares of TSLA is measured from $214.50 a share. At $210.00 now, that's -$2.25 (-2.10%) today."
        )
        let flat = GlossaryExampleContext(symbol: "MSFT", shares: 1, lastPrice: 400, dayReferencePrice: 400)
        XCTAssertEqual(
            term.example(context: flat),
            "Today's change for your 1 share of MSFT is measured from $400.00 a share. At $400.00 now, that's no change so far today."
        )
        // Without a day reference (nothing held), the generic example is used.
        let noReference = GlossaryExampleContext(symbol: "AAPL", shares: 3, lastPrice: 200)
        XCTAssertEqual(term.example(context: noReference), term.fallbackExample)

        // Total return points to the new entry, so the two are explicitly told apart.
        XCTAssertEqual(
            Glossary.term(.totalReturn).definition,
            "How much your whole account is up or down since you started, in dollars and as a percent. For just today's move, see Today's change."
        )
    }

    func testEqualWeightComparisonCopyAndLiveExample() {
        let term = Glossary.term(.equalWeightComparison)
        XCTAssertEqual(term.title, "Equal-weight comparison")
        XCTAssertEqual(term.accessibilityLabel, "What is an equal-weight comparison?")
        XCTAssertEqual(GlossaryKey.equalWeightComparison.accessibilityIdentifier, "info_equal_weight_comparison")
        XCTAssertEqual(
            term.definition,
            "A what-if that splits your starting balance equally across every stock in the practice market on the day your account started, then holds them without trading. None of it is kept as cash, and fees aren't counted. It uses this practice market's simulated prices, not real-world data. It's a reference point, not advice, and past results in the practice market don't predict future ones."
        )
        XCTAssertTrue(term.definition.contains("not real-world data"))
        XCTAssertTrue(term.definition.contains("not advice"))
        XCTAssertTrue(term.definition.contains("don't predict future ones"))
        XCTAssertEqual(
            term.example(context: .empty),
            "With $14,000.00 and 14 stocks, each stock gets $1,000.00. If one started at $100.00, that buys 10 shares, worth $1,100.00 at $110.00. The what-if adds up all 14 stocks the same way."
        )

        let live = GlossaryExampleContext(
            equity: Decimal(10_420), startingCash: Decimal(10_000),
            equalWeight: EqualWeightReference(value: Decimal(10_310), symbolCount: 14)
        )
        XCTAssertEqual(
            term.example(context: live),
            "Your account started with $10,000.00. Split equally across 14 practice-market stocks that day and held, it would be worth $10,310.00 now. Your portfolio is worth $10,420.00."
        )
        var single = live
        single.equalWeight = EqualWeightReference(value: Decimal(10_000), symbolCount: 1)
        XCTAssertTrue(term.example(context: single).contains("across 1 practice-market stock that day"))

        // Without a recorded reference (an older account), the generic example is used.
        let noReference = GlossaryExampleContext(equity: Decimal(10_420), startingCash: Decimal(10_000))
        XCTAssertEqual(term.example(context: noReference), term.fallbackExample)
    }

    // MARK: - Component

    func testFractionalSharesCopyAndLiveExamples() {
        let term = Glossary.term(.fractionalShares)
        XCTAssertEqual(term.title, "Fractional shares")
        XCTAssertEqual(term.accessibilityLabel, "What is a fractional share?")
        XCTAssertEqual(GlossaryKey.fractionalShares.accessibilityIdentifier, "info_fractional_shares")
        XCTAssertEqual(
            term.definition,
            "You don't have to buy a whole share. You can own part of one, and its value moves with the stock price just like a whole share."
        )
        XCTAssertEqual(
            term.example(context: .empty),
            "If a stock is $500.00 a share, $50.00 buys 0.1 of a share. If the price rises to $550.00, that part is worth $55.00."
        )

        // With a quote but nothing typed, the example uses $50.
        let quoteOnly = GlossaryExampleContext(symbol: "COST", lastPrice: Decimal(string: "914.22")!)
        XCTAssertEqual(
            term.example(context: quoteOnly),
            "In this practice account, $50.00 of COST at $914.22 is about 0.0546 of a share. Its value goes up and down with the price."
        )

        // A typed amount that buys more than one share says "shares", not "of a share".
        var cheap = GlossaryExampleContext(symbol: "AMD", lastPrice: Decimal(string: "160.37")!)
        cheap.amount = Decimal(500)
        XCTAssertEqual(
            term.example(context: cheap),
            "In this practice account, $500.00 of AMD at $160.37 is about 3.1177 shares. Its value goes up and down with the price."
        )
    }

    func testInfoButtonMeetsMinimumHitTargetAndAccessibility() {
        let button = AppInfoButton(key: .estimatedTotal)
        // Lay it out the way screens do (hugging inside a stack) and measure the real frame.
        let container = UIView(frame: CGRect(x: 0, y: 0, width: 320, height: 200))
        let label = UILabel()
        label.text = "Estimated Total"
        let row = AppInfoButton.captionRow(label, button: button)
        row.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            row.topAnchor.constraint(equalTo: container.topAnchor)
        ])
        container.layoutIfNeeded()
        XCTAssertGreaterThanOrEqual(button.frame.width, 44)
        XCTAssertGreaterThanOrEqual(button.frame.height, 44)
        XCTAssertEqual(button.accessibilityLabel, "What is the estimated total?")
        XCTAssertEqual(button.accessibilityIdentifier, "info_estimated_total")
        XCTAssertTrue(button.accessibilityTraits.contains(.button))
    }

    func testSheetShowsTermAndLiveExample() {
        let sheet = GlossarySheetViewController.makeSheet(for: .buyingPower, context: GlossaryExampleContext(cash: Decimal(50)))
        sheet.loadViewIfNeeded()
        let labels = allLabels(in: sheet.view).compactMap(\.text)
        XCTAssertTrue(labels.contains("Buying power"))
        XCTAssertTrue(labels.contains(Glossary.term(.buyingPower).definition))
        XCTAssertTrue(labels.contains("You have $50.00 you can spend on stock right now."))
        XCTAssertEqual(sheet.sheetPresentationController?.detents.count, 1)
        XCTAssertTrue(sheet.sheetPresentationController?.prefersGrabberVisible ?? false)
        XCTAssertGreaterThan(sheet.fittingHeight(maxHeight: 10_000), 100)
    }

    private func allLabels(in view: UIView) -> [UILabel] {
        view.subviews.flatMap { sub -> [UILabel] in
            if let label = sub as? UILabel { return [label] }
            return allLabels(in: sub)
        }
    }
}
