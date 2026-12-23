import XCTest
import RxBlocking
import RxCocoa
import RxSwift
@testable import TradingApp

final class TradeAmountOrderTests: XCTestCase {

    private func d(_ string: String) -> Decimal { Decimal(string: string)! }

    private func buy(_ amount: String, price: String = "914.22", cash: String = "1000") -> TradeAmountOrder {
        TradeAmountOrder.evaluate(amount: d(amount), price: d(price), side: .buy, availableCash: d(cash), ownedShares: 0)
    }

    private func sell(_ amount: String, price: String, owned: String) -> TradeAmountOrder {
        TradeAmountOrder.evaluate(amount: d(amount), price: d(price), side: .sell, availableCash: 0, ownedShares: d(owned))
    }

    func testBuyWorksOutSharesAndTheRealTotal() {
        let order = buy("50")
        XCTAssertEqual(order.shares, d("0.0546"))
        XCTAssertEqual(order.total, d("49.92"))
        XCTAssertNil(order.issue)
        XCTAssertTrue(order.canSubmit)
    }

    func testOneDollarIsTheMinimum() {
        XCTAssertEqual(buy("0.99").issue, .belowMinimum)
        XCTAssertFalse(buy("0.99").canSubmit)
        let oneDollar = buy("1.00")
        XCTAssertNil(oneDollar.issue)
        XCTAssertEqual(oneDollar.shares, d("0.001"), "$1 of a $914.22 stock is 0.0010 shares")
        XCTAssertTrue(oneDollar.canSubmit)
    }

    func testAmountEqualToBuyingPowerIsAllowedAndOneCentOverIsNot() {
        XCTAssertNil(buy("1000.00").issue)
        XCTAssertTrue(buy("1000.00").canSubmit)
        XCTAssertLessThanOrEqual(buy("1000.00").total, 1_000)
        XCTAssertEqual(buy("1000.01").issue, .overBuyingPower(available: 1_000))
        XCTAssertFalse(buy("1000.01").canSubmit)
    }

    func testAnAmountThatRoundsToZeroSharesIsRejected() {
        let order = buy("1", price: "20000")
        XCTAssertEqual(order.shares, 0)
        XCTAssertEqual(order.issue, .tooSmallForAnyShares)
        XCTAssertFalse(order.canSubmit)
        // A zero price can't buy anything either.
        XCTAssertEqual(buy("5", price: "0").issue, .tooSmallForAnyShares)
    }

    func testNothingEnteredIsNotAnErrorButCannotSubmit() {
        let order = buy("0")
        XCTAssertNil(order.issue)
        XCTAssertFalse(order.canSubmit)
    }

    func testSellAbovePositionValueIsRejectedWithoutClamping() {
        // 0.0547 x $200.00 = $10.94.
        XCTAssertEqual(sell("10.95", price: "200", owned: "0.0547").issue, .overPositionValue(value: d("10.94")))
        let exact = sell("10.94", price: "200", owned: "0.0547")
        XCTAssertNil(exact.issue)
        XCTAssertEqual(exact.shares, d("0.0547"))
        XCTAssertEqual(sell("1", price: "200", owned: "0").issue, .overPositionValue(value: 0))
    }

    func testAPositionWorthLessThanTheMinimumPointsToSellAll() {
        // 0.0025 x $200.00 = $0.50: $1 is over the value and $0.50 is under the minimum,
        // so every amount points to Sell All instead of bouncing between two errors.
        for amount in ["0.5", "1", "0.01"] {
            let order = sell(amount, price: "200", owned: "0.0025")
            XCTAssertEqual(order.issue, .positionBelowMinimum, amount)
            XCTAssertFalse(order.canSubmit, amount)
        }
        XCTAssertNil(sell("0", price: "200", owned: "0.0025").issue, "Nothing typed is not an error")
        XCTAssertEqual(
            TradeAmountOrder.message(for: .positionBelowMinimum, symbol: "AAPL", side: .sell),
            "Your AAPL is worth less than $1.00. Tap Sell All to sell it."
        )
    }

    func testSellNeverWorksOutMoreSharesThanOwned() {
        // 3 x $0.335 = $1.005, shown as $1.01; $1.01 / $0.335 = 3.0149 shares, more than owned.
        let order = sell("1.01", price: "0.335", owned: "3")
        XCTAssertNil(order.issue)
        XCTAssertEqual(order.shares, 3)
        XCTAssertLessThanOrEqual(order.total, d("1.01"))
    }

    func testMessagesArePlainAndPinned() {
        XCTAssertEqual(TradeAmountOrder.message(for: .belowMinimum, symbol: "COST", side: .buy), "Enter at least $1.00.")
        XCTAssertEqual(
            TradeAmountOrder.message(for: .overBuyingPower(available: d("500")), symbol: "COST", side: .buy),
            "That's more than your $500.00 buying power."
        )
        XCTAssertEqual(
            TradeAmountOrder.message(for: .overPositionValue(value: d("49.95")), symbol: "COST", side: .sell),
            "You own about $49.95 of COST. Enter that or less, or tap Sell All."
        )
        XCTAssertEqual(
            TradeAmountOrder.message(for: .tooSmallForAnyShares, symbol: "COST", side: .buy),
            "That amount is too small to buy any of COST."
        )
        XCTAssertEqual(
            TradeAmountOrder.message(for: .tooSmallForAnyShares, symbol: "COST", side: .sell),
            "That amount is too small to sell any of COST."
        )
    }

    func testSpokenCurrency() {
        XCTAssertEqual(Formatters.spokenCurrency(50), "50 dollars")
        XCTAssertEqual(Formatters.spokenCurrency(1), "1 dollar")
        XCTAssertEqual(Formatters.spokenCurrency(d("914.22")), "914 dollars and 22 cents")
        XCTAssertEqual(Formatters.spokenCurrency(d("1.01")), "1 dollar and 1 cent")
        XCTAssertEqual(Formatters.spokenCurrency(d("0.75")), "75 cents")
        XCTAssertEqual(Formatters.spokenCurrency(0), "0 dollars")
    }
}

/// The real interactor and in-memory Core Data repository: buy $50, sell part by dollar
/// amount, then Sell All, and check the stored positions and realized gains agree.
final class TradeAmountRepositoryTests: XCTestCase {

    private func d(_ string: String) -> Decimal { Decimal(string: string)! }

    private let market = FakeMarketSimulator(tickers: [
        Ticker(symbol: "COST", name: "Costco Wholesale", sector: "Consumer", initialPrice: Decimal(string: "914.22")!, annualDrift: 0.1, annualVolatility: 0.2)
    ], defaultSymbols: ["COST"])

    private func trade(
        _ side: TradeSide,
        repository: PortfolioRepository,
        _ form: (TradePresenter) -> Void
    ) throws -> TradeFillSummary {
        let presenter = TradePresenter(
            symbol: "COST",
            side: side,
            interactor: TradeInteractor(symbol: "COST", marketSimulator: market, repository: repository),
            router: NoopRouter()
        )
        let disposeBag = DisposeBag()
        let ready = expectation(description: "form ready")
        presenter.viewModelDriver.asObservable().take(1).subscribe(onNext: { _ in ready.fulfill() }).disposed(by: disposeBag)
        wait(for: [ready], timeout: 2)

        form(presenter)
        let filled = expectation(description: "filled")
        var summary: TradeFillSummary?
        presenter.fillSummaryDriver.compactMap { $0 }.drive(onNext: {
            summary = $0
            filled.fulfill()
        }).disposed(by: disposeBag)
        presenter.confirmOrder()
        wait(for: [filled], timeout: 5)
        return try XCTUnwrap(summary)
    }

    private func type(_ keys: String, into presenter: TradePresenter) {
        for key in keys {
            presenter.handleKeypad(key == "." ? .decimalPoint : .digit(String(key)))
        }
    }

    func testBuyByAmountPartialSellBySellAllKeepsRealizedGainsAndPositionsInStep() throws {
        let repository = PortfolioRepository(persistenceController: PersistenceController(inMemory: true))

        let bought = try trade(.buy, repository: repository) { presenter in
            presenter.selectEntryMode(.amount)
            self.type("50", into: presenter)
        }
        XCTAssertEqual(bought.detail, "Bought 0.0546 shares of COST at $914.22")
        XCTAssertEqual(bought.totalText, "Total $49.92")
        XCTAssertEqual(bought.note, "You asked for $50.00; the leftover $0.08 stays in your cash.")

        market.emitQuote(symbol: "COST", price: d("950.00"))
        let partial = try trade(.sell, repository: repository) { presenter in
            presenter.selectEntryMode(.amount)
            self.type("20", into: presenter)
        }
        // 20 / 950 = 0.021052..., rounded down.
        XCTAssertEqual(partial.detail, "Sold 0.021 shares of COST at $950.00")
        XCTAssertEqual(partial.totalText, "Total $19.95")
        XCTAssertEqual(partial.note, "You asked for $20.00; shares round down, so you got $19.95.")

        var orders = try XCTUnwrap(repository.orders.toBlocking().first())
        var stored = try XCTUnwrap(repository.positions.toBlocking().first())
        XCTAssertEqual(stored, [PositionRecord(symbol: "COST", shares: d("0.0336"), avgCost: d("914.22"))])
        XCTAssertEqual(RealizedGainsCalculator.calculate(orders).heldPositions, ["COST": stored[0]])

        let closed = try trade(.sell, repository: repository) { $0.sellAll() }
        XCTAssertEqual(closed.detail, "Sold 0.0336 shares of COST at $950.00")
        XCTAssertNil(closed.note)

        orders = try XCTUnwrap(repository.orders.toBlocking().first())
        stored = try XCTUnwrap(repository.positions.toBlocking().first())
        XCTAssertTrue(stored.isEmpty, "Sell All closes the position with nothing left over")
        let realized = RealizedGainsCalculator.calculate(orders)
        XCTAssertTrue(realized.heldPositions.isEmpty)
        // (950.00 - 914.22) x 0.021 = $0.75138 and x 0.0336 = $1.202208, each rounded to cents.
        XCTAssertEqual(realized.salesByOrderId.values.map(\.realizedAmount).sorted(), [d("0.75"), d("1.2")])
        XCTAssertEqual(realized.total, d("1.95"))
    }
}

private final class NoopRouter: TradeRouterProtocol {
    func presentGlossary(_ term: GlossaryKey, context: GlossaryExampleContext) {}
    func dismiss() {}
}
