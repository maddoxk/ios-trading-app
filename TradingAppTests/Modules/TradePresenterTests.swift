import XCTest
import RxCocoa
import RxRelay
import RxSwift
import RxTest
@testable import TradingApp

private final class FakeTradeInteractor: TradeInteractorProtocol {
    let quoteRelay: BehaviorRelay<Quote>
    let accountRelay: BehaviorRelay<AccountSummary>
    let positionRelay: BehaviorRelay<PositionRecord?>
    /// Overrides the echoed fill when set.
    var nextSubmitResult: Single<OrderRecord>?
    private(set) var submittedOrders: [(side: TradeSide, shares: Decimal, price: Decimal)] = []
    private let symbol: String

    init(
        price: Decimal = Decimal(string: "200.00")!,
        cash: Decimal = Decimal(1_000),
        ownedShares: Decimal = Decimal.zero,
        symbol: String = "AAPL"
    ) {
        self.symbol = symbol
        let ticker = Ticker(symbol: symbol, name: "Apple Inc.", sector: "Tech", initialPrice: price, annualDrift: 0.1, annualVolatility: 0.2)
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        self.quoteRelay = BehaviorRelay(value: Quote(
            ticker: ticker,
            price: price,
            openPrice: price,
            highPrice: price,
            lowPrice: price,
            volume: 100,
            timestamp: now
        ))
        self.accountRelay = BehaviorRelay(value: AccountSummary(cash: cash, startingCash: Decimal(10_000), createdAt: now))
        self.positionRelay = BehaviorRelay(value: ownedShares > .zero ? PositionRecord(symbol: symbol, shares: ownedShares, avgCost: price) : nil)
    }

    func emitPrice(_ price: Decimal) {
        let old = quoteRelay.value
        quoteRelay.accept(Quote(
            ticker: old.ticker,
            price: price,
            openPrice: old.openPrice,
            highPrice: max(old.highPrice, price),
            lowPrice: min(old.lowPrice, price),
            volume: old.volume,
            timestamp: old.timestamp.addingTimeInterval(0.5)
        ))
    }

    var quote: Observable<Quote> { quoteRelay.asObservable() }
    var account: Observable<AccountSummary> { accountRelay.asObservable() }
    var position: Observable<PositionRecord?> { positionRelay.asObservable() }
    func submitOrder(side: TradeSide, shares: Decimal, price: Decimal) -> Single<OrderRecord> {
        submittedOrders.append((side, shares, price))
        return nextSubmitResult ?? .just(OrderRecord(
            id: UUID(),
            symbol: symbol,
            side: side,
            shares: shares,
            price: price,
            filledAt: Date(timeIntervalSince1970: 1_700_000_000)
        ))
    }
    func submitLimitOrder(side: TradeSide, shares: Decimal, limitPrice: Decimal) -> Single<LimitOrderRecord> {
        .just(LimitOrderRecord(
            id: UUID(),
            symbol: "AAPL",
            side: side,
            shares: shares,
            limitPrice: limitPrice,
            status: .pending,
            createdAt: Date(),
            filledAt: nil
        ))
    }
}

private final class SpyTradeRouter: TradeRouterProtocol {
    var didDismiss = false
    var glossaryRequests: [(GlossaryKey, GlossaryExampleContext)] = []
    func dismiss() { didDismiss = true }
    func presentGlossary(_ term: GlossaryKey, context: GlossaryExampleContext) {
        glossaryRequests.append((term, context))
    }
}

final class TradePresenterTests: XCTestCase {

    func testKeypadInputAndBuyingPowerValidation() {
        let scheduler = TestScheduler(initialClock: 0)
        let disposeBag = DisposeBag()
        let interactor = FakeTradeInteractor(price: Decimal(200), cash: Decimal(1_000))
        let router = SpyTradeRouter()
        let presenter = TradePresenter(symbol: "AAPL", side: .buy, interactor: interactor, router: router)

        let vmObserver = scheduler.createObserver(TradeViewModel.self)
        presenter.viewModelDriver.drive(vmObserver).disposed(by: disposeBag)

        scheduler.scheduleAt(10) {
            presenter.handleKeypad(.digit("5"))
        }
        scheduler.scheduleAt(20) {
            presenter.handleKeypad(.digit("0")) // 50 shares * $200 = $10,000 > $1,000
        }
        scheduler.scheduleAt(30) {
            presenter.handleKeypad(.backspace) // back to 5 shares ($1,000 <= $1,000)
        }
        scheduler.start()

        let states = vmObserver.events.compactMap { $0.value.element }
        XCTAssertEqual(states[0].quantityText, "0")
        XCTAssertFalse(states[0].canSubmit)

        XCTAssertEqual(states[1].quantityText, "5")
        XCTAssertEqual(states[1].estimatedTotalText, "$1,000.00")
        XCTAssertTrue(states[1].canSubmit)
        XCTAssertNil(states[1].validationMessage)

        XCTAssertEqual(states[2].quantityText, "50")
        XCTAssertFalse(states[2].canSubmit)
        XCTAssertNotNil(states[2].validationMessage)

        XCTAssertEqual(states[3].quantityText, "5")
        XCTAssertTrue(states[3].canSubmit)
    }

    func testConfirmOrderEmitsFillSummaryOnSuccess() {
        let disposeBag = DisposeBag()
        let interactor = FakeTradeInteractor(price: Decimal(200), cash: Decimal(1_000))
        let router = SpyTradeRouter()
        let presenter = TradePresenter(symbol: "AAPL", side: .buy, interactor: interactor, router: router)

        let vmExp = expectation(description: "View model ready")
        presenter.viewModelDriver
            .asObservable()
            .take(1)
            .subscribe(onNext: { _ in vmExp.fulfill() })
            .disposed(by: disposeBag)
        wait(for: [vmExp], timeout: 1.0)

        let fillExp = expectation(description: "Order filled")
        var filled: TradeFillSummary?
        presenter.fillSummaryDriver
            .compactMap { $0 }
            .drive(onNext: { summary in
                filled = summary
                fillExp.fulfill()
            })
            .disposed(by: disposeBag)

        presenter.handleKeypad(.digit("2"))
        presenter.confirmOrder()

        wait(for: [fillExp], timeout: 2.0)
        XCTAssertEqual(filled?.title, "Order Filled")
        XCTAssertEqual(filled?.totalText, "Total $400.00")

        presenter.dismiss()
        XCTAssertTrue(router.didDismiss)
    }

    func testLimitOrderModeAcceptsLimitPriceAndPlacesPendingOrder() {
        let disposeBag = DisposeBag()
        let interactor = FakeTradeInteractor(price: Decimal(200), cash: Decimal(1_000))
        let router = SpyTradeRouter()
        let presenter = TradePresenter(symbol: "AAPL", side: .buy, interactor: interactor, router: router)

        let vmExp = expectation(description: "View model ready")
        presenter.viewModelDriver
            .asObservable()
            .take(1)
            .subscribe(onNext: { _ in vmExp.fulfill() })
            .disposed(by: disposeBag)
        wait(for: [vmExp], timeout: 1.0)

        presenter.selectOrderType(.limit)
        presenter.handleKeypad(.digit("4")) // 4 shares
        presenter.selectInputField(.limitPrice)
        // Replace prefilled 200.00 using backspaces then enter 150
        for _ in 0..<6 { presenter.handleKeypad(.backspace) }
        presenter.handleKeypad(.digit("1"))
        presenter.handleKeypad(.digit("5"))
        presenter.handleKeypad(.digit("0"))

        let fillExp = expectation(description: "Limit order placed")
        var summary: TradeFillSummary?
        presenter.fillSummaryDriver
            .compactMap { $0 }
            .drive(onNext: { s in
                summary = s
                fillExp.fulfill()
            })
            .disposed(by: disposeBag)

        presenter.confirmOrder()
        wait(for: [fillExp], timeout: 2.0)

        XCTAssertEqual(summary?.title, "Limit Order Placed")
        XCTAssertEqual(summary?.totalText, "Reserved $600.00")
    }

    func testTypingOverPrefilledLimitPriceReplacesIt() {
        let disposeBag = DisposeBag()
        let interactor = FakeTradeInteractor(price: Decimal(string: "173.81")!, cash: Decimal(10_000))
        let presenter = TradePresenter(symbol: "AAPL", side: .buy, interactor: interactor, router: SpyTradeRouter())

        var latest: TradeViewModel?
        presenter.viewModelDriver.drive(onNext: { latest = $0 }).disposed(by: disposeBag)

        presenter.selectOrderType(.limit)
        XCTAssertEqual(latest?.limitPriceText, "173.81")

        presenter.selectInputField(.limitPrice)
        presenter.handleKeypad(.digit("1"))
        presenter.handleKeypad(.digit("5"))
        presenter.handleKeypad(.digit("0"))

        XCTAssertEqual(latest?.limitPriceText, "150", "First keystroke after focusing a prefilled field should replace it")
    }

    func testRefocusingSharesFieldReplacesOnNextDigit() {
        let disposeBag = DisposeBag()
        let presenter = TradePresenter(symbol: "AAPL", side: .buy, interactor: FakeTradeInteractor(), router: SpyTradeRouter())
        var latest: TradeViewModel?
        presenter.viewModelDriver.drive(onNext: { latest = $0 }).disposed(by: disposeBag)

        presenter.selectOrderType(.limit)
        presenter.handleKeypad(.digit("3"))
        presenter.selectInputField(.limitPrice)
        presenter.selectInputField(.shares)
        presenter.handleKeypad(.digit("7"))

        XCTAssertEqual(latest?.quantityText, "7")
    }

    func testInfoTapRoutesKeyWithLiveTradeContext() {
        let scheduler = TestScheduler(initialClock: 0)
        // Drivers deliver on the mocked SharingScheduler, so caching and assertions are
        // deterministic and independent of main-queue timing.
        SharingScheduler.mock(scheduler: scheduler) {
            let disposeBag = DisposeBag()
            let interactor = FakeTradeInteractor(price: Decimal(200), cash: Decimal(2_340))
            let router = SpyTradeRouter()
            let presenter = TradePresenter(symbol: "AAPL", side: .buy, interactor: interactor, router: router)
            let vmObserver = scheduler.createObserver(TradeViewModel.self)
            presenter.viewModelDriver.drive(vmObserver).disposed(by: disposeBag)

            scheduler.scheduleAt(10) { presenter.handleKeypad(.digit("3")) }
            scheduler.scheduleAt(20) { presenter.didTapInfo(.buyingPower) }
            scheduler.scheduleAt(30) { presenter.didTapInfo(.estimatedTotal) }
            scheduler.start()

            XCTAssertEqual(router.glossaryRequests.map(\.0), [.buyingPower, .estimatedTotal])
            let context = router.glossaryRequests[0].1
            XCTAssertEqual(context.cash, Decimal(2_340))
            XCTAssertEqual(context.shares, Decimal(3))
            XCTAssertEqual(context.lastPrice, Decimal(200))
            XCTAssertEqual(context.symbol, "AAPL")
            XCTAssertEqual(context.side, .buy)
            XCTAssertNil(context.limitPrice, "Market orders must not quote a limit price")
            XCTAssertEqual(
                Glossary.term(.estimatedTotal).example(context: router.glossaryRequests[1].1),
                "3 shares at $200.00 each is an estimated $600.00. If the price moves before the order fills, the final total moves with it."
            )
        }
    }

    func testInfoTapIncludesLimitPriceOnlyForLimitOrders() {
        let scheduler = TestScheduler(initialClock: 0)
        // Drivers deliver on the mocked SharingScheduler, so caching and assertions are
        // deterministic and independent of main-queue timing.
        SharingScheduler.mock(scheduler: scheduler) {
            let disposeBag = DisposeBag()
            let interactor = FakeTradeInteractor(price: Decimal(200), cash: Decimal(1_000))
            let router = SpyTradeRouter()
            let presenter = TradePresenter(symbol: "AAPL", side: .buy, interactor: interactor, router: router)
            presenter.viewModelDriver.drive().disposed(by: disposeBag)

            // The limit field prefills from the cached quote, so select it after the first emission.
            scheduler.scheduleAt(10) { presenter.selectOrderType(.limit) }
            scheduler.scheduleAt(20) { presenter.didTapInfo(.orderType) }
            scheduler.scheduleAt(30) { presenter.selectOrderType(.market) }
            scheduler.scheduleAt(40) { presenter.didTapInfo(.orderType) }
            scheduler.start()

            XCTAssertEqual(router.glossaryRequests.map(\.0), [.orderType, .orderType])
            XCTAssertEqual(router.glossaryRequests[0].1.limitPrice, Decimal(200))
            XCTAssertEqual(router.glossaryRequests[0].1.lastPrice, Decimal(200))
            XCTAssertNil(router.glossaryRequests[1].1.limitPrice, "Market orders must not quote a limit price")
        }
    }

    func testInfoTapDoesNotChangeOrderFormState() {
        let scheduler = TestScheduler(initialClock: 0)
        // Drivers deliver on the mocked SharingScheduler, so caching and assertions are
        // deterministic and independent of main-queue timing.
        SharingScheduler.mock(scheduler: scheduler) {
            let disposeBag = DisposeBag()
            let interactor = FakeTradeInteractor(price: Decimal(200), cash: Decimal(1_000))
            let router = SpyTradeRouter()
            let presenter = TradePresenter(symbol: "AAPL", side: .buy, interactor: interactor, router: router)
            let vmObserver = scheduler.createObserver(TradeViewModel.self)
            presenter.viewModelDriver.drive(vmObserver).disposed(by: disposeBag)

            scheduler.scheduleAt(10) { presenter.handleKeypad(.digit("2")) }
            scheduler.scheduleAt(20) { presenter.didTapInfo(.orderType) }
            scheduler.scheduleAt(30) { presenter.handleKeypad(.digit("5")) }
            scheduler.start()

            let quantities = vmObserver.events.compactMap { $0.value.element?.quantityText }
            XCTAssertEqual(quantities, ["0", "2", "25"], "Opening an explainer must not emit or reset form state")
            XCTAssertFalse(router.didDismiss)
        }
    }
}

final class KeypadEntryBufferTests: XCTestCase {

    func testFirstDigitReplacesPrefilledValueThenAppends() {
        var buffer = KeypadEntryBuffer(text: "173.81", maxDecimals: 2, maxLength: 9, replacesOnNextEntry: true)
        buffer.apply(.digit("1"))
        buffer.apply(.digit("5"))
        XCTAssertEqual(buffer.text, "15")
    }

    func testDecimalPointReplacesPrefilledValueWithLeadingZero() {
        var buffer = KeypadEntryBuffer(text: "173.81", maxDecimals: 2, maxLength: 9, replacesOnNextEntry: true)
        buffer.apply(.decimalPoint)
        buffer.apply(.digit("5"))
        XCTAssertEqual(buffer.text, "0.5")
    }

    func testBackspaceEditsPrefilledValueInsteadOfReplacing() {
        var buffer = KeypadEntryBuffer(text: "173.81", maxDecimals: 2, maxLength: 9, replacesOnNextEntry: true)
        buffer.apply(.backspace)
        buffer.apply(.digit("9"))
        XCTAssertEqual(buffer.text, "173.89")
    }

    func testRespectsDecimalAndLengthLimits() {
        var buffer = KeypadEntryBuffer(text: "1.25", maxDecimals: 2, maxLength: 9)
        buffer.apply(.digit("9"))
        XCTAssertEqual(buffer.text, "1.25")

        var long = KeypadEntryBuffer(text: "12345678", maxDecimals: 4, maxLength: 8)
        long.apply(.digit("9"))
        XCTAssertEqual(long.text, "12345678")
    }

    func testBackspaceToEmptyFallsBackToZero() {
        var buffer = KeypadEntryBuffer(text: "7", maxDecimals: 4, maxLength: 9)
        buffer.apply(.backspace)
        XCTAssertEqual(buffer.text, "0")
        buffer.apply(.digit("4"))
        XCTAssertEqual(buffer.text, "4")
    }
}

/// Dollar-amount entry ("Buy $50 of COST") and Sell All. Every run uses `SharingScheduler.mock`
/// so the Driver, the cached quote and the fill all land on exact virtual ticks.
final class TradePresenterAmountTests: XCTestCase {

    private func d(_ string: String) -> Decimal { Decimal(string: string)! }

    private struct Run {
        let presenter: TradePresenter
        let router: SpyTradeRouter
        let states: [TradeViewModel]
        let fills: [TradeFillSummary]
        var last: TradeViewModel { states[states.count - 1] }
    }

    /// Runs `steps` at their virtual times and collects every view model and fill.
    private func run(
        _ interactor: FakeTradeInteractor,
        side: TradeSide = .buy,
        symbol: String = "AAPL",
        _ steps: [(TestTime, (TradePresenter) -> Void)]
    ) -> Run {
        let scheduler = TestScheduler(initialClock: 0)
        var result: Run!
        SharingScheduler.mock(scheduler: scheduler) {
            let disposeBag = DisposeBag()
            let router = SpyTradeRouter()
            let presenter = TradePresenter(symbol: symbol, side: side, interactor: interactor, router: router)
            let vmObserver = scheduler.createObserver(TradeViewModel.self)
            let fillObserver = scheduler.createObserver(TradeFillSummary.self)
            presenter.viewModelDriver.drive(vmObserver).disposed(by: disposeBag)
            presenter.fillSummaryDriver.compactMap { $0 }.drive(fillObserver).disposed(by: disposeBag)
            for (time, step) in steps {
                scheduler.scheduleAt(time) { step(presenter) }
            }
            scheduler.start()
            result = Run(
                presenter: presenter,
                router: router,
                states: vmObserver.events.compactMap { $0.value.element },
                fills: fillObserver.events.compactMap { $0.value.element }
            )
        }
        return result
    }

    private func type(_ keys: String) -> (TradePresenter) -> Void {
        { presenter in
            for key in keys {
                presenter.handleKeypad(key == "." ? .decimalPoint : .digit(String(key)))
            }
        }
    }

    private let amountNote = "Rounded down so you never spend more than your amount. The final count uses the price when you confirm."

    // MARK: - Defaults

    func testSharesIsTheDefaultAndTheToggleShowsForMarketOrders() {
        let result = run(FakeTradeInteractor(), [])
        let vm = result.last
        XCTAssertEqual(vm.entryMode, .shares)
        XCTAssertTrue(vm.showsEntryModeControl)
        XCTAssertNil(vm.entryModeNote)
        XCTAssertEqual(vm.quantityCaption, "Shares")
        XCTAssertEqual(vm.quantityText, "0")
        XCTAssertNil(vm.quantityAccessibilityLabel)
        XCTAssertNil(vm.estimateText)
        XCTAssertNil(vm.estimateNote)
        XCTAssertFalse(vm.showsSellAll, "Sell All is for sells only")
    }

    // MARK: - Live estimate

    func testAmountModeShowsALiveEstimateThatFollowsTheQuote() {
        let interactor = FakeTradeInteractor(price: d("914.22"), cash: 1_000)
        let result = run(interactor, [
            (10, { $0.selectEntryMode(.amount) }),
            (20, type("50")),
            (30, { _ in interactor.emitPrice(self.d("900.00")) })
        ])

        let entered = result.states[result.states.count - 2]
        XCTAssertEqual(entered.entryMode, .amount)
        XCTAssertEqual(entered.quantityCaption, "Amount")
        XCTAssertEqual(entered.quantityText, "$50")
        XCTAssertEqual(entered.quantityAccessibilityLabel, "50 dollars")
        // 50 / 914.22 = 0.054691..., rounded down (not to nearest, which would be 0.0547).
        XCTAssertEqual(entered.estimateText, "≈ 0.0546 shares at $914.22")
        XCTAssertEqual(entered.estimateAccessibilityLabel, "About 0.0546 shares at 914 dollars and 22 cents")
        XCTAssertEqual(entered.estimateNote, amountNote)
        XCTAssertEqual(entered.estimatedTotalText, "$49.92", "The real cost, at most the amount")
        XCTAssertEqual(entered.balanceLabelText, "Buying power $1,000.00")
        XCTAssertNil(entered.validationMessage)
        XCTAssertTrue(entered.canSubmit)

        XCTAssertEqual(result.last.estimateText, "≈ 0.0555 shares at $900.00")
        XCTAssertEqual(result.last.estimatedTotalText, "$49.95")
        XCTAssertEqual(result.last.quantityText, "$50", "A tick never touches what was typed")
    }

    func testEmptyAmountShowsAZeroEstimateWithoutAnError() {
        let result = run(FakeTradeInteractor(price: d("914.22")), [(10, { $0.selectEntryMode(.amount) })])
        XCTAssertEqual(result.last.quantityText, "$0")
        XCTAssertEqual(result.last.quantityAccessibilityLabel, "0 dollars")
        XCTAssertEqual(result.last.estimateText, "≈ 0 shares at $914.22")
        XCTAssertNil(result.last.validationMessage)
        XCTAssertFalse(result.last.canSubmit)
    }

    func testAmountKeypadTakesAtMostTwoDecimals() {
        let result = run(FakeTradeInteractor(), [
            (10, { $0.selectEntryMode(.amount) }),
            (20, type("12.349"))
        ])
        XCTAssertEqual(result.last.quantityText, "$12.34")
        XCTAssertEqual(result.last.quantityAccessibilityLabel, "12 dollars and 34 cents")
    }

    // MARK: - Confirm

    func testConfirmRecomputesSharesAtTheLatestQuoteAndTheReceiptShowsTheRealCost() {
        let interactor = FakeTradeInteractor(price: d("914.22"), cash: 1_000)
        let result = run(interactor, [
            (10, { $0.selectEntryMode(.amount) }),
            (20, type("50")),
            // The price moves after the ≈ 0.0546 estimate was drawn.
            (30, { _ in interactor.emitPrice(self.d("880.00")) }),
            (40, { $0.confirmOrder() })
        ])

        XCTAssertEqual(interactor.submittedOrders.count, 1)
        let submitted = interactor.submittedOrders[0]
        XCTAssertEqual(submitted.side, .buy)
        XCTAssertEqual(submitted.shares, d("0.0568"), "floor(50 / 880, 4)")
        XCTAssertEqual(submitted.price, d("880.00"), "Fills at the latest quote")

        XCTAssertEqual(result.fills, [TradeFillSummary(
            title: "Order Filled",
            detail: "Bought 0.0568 shares of AAPL at $880.00",
            totalText: "Total $49.98",
            note: "You asked for $50.00; the leftover $0.02 stays in your cash."
        )])
        let total = PortfolioMath.estimatedOrderTotal(shares: submitted.shares, price: submitted.price)
        XCTAssertLessThanOrEqual(total, 50)
    }

    func testReceiptHasNoNoteWhenTheCostMatchesTheAmountExactly() {
        let interactor = FakeTradeInteractor(price: 200, cash: 1_000)
        let result = run(interactor, [
            (10, { $0.selectEntryMode(.amount) }),
            (20, type("50")),
            (30, { $0.confirmOrder() })
        ])
        XCTAssertEqual(interactor.submittedOrders.first?.shares, d("0.25"))
        XCTAssertEqual(result.fills, [TradeFillSummary(
            title: "Order Filled",
            detail: "Bought 0.25 shares of AAPL at $200.00",
            totalText: "Total $50.00"
        )])
    }

    func testShareOrdersStillSubmitTheTypedCountWithNoNote() {
        let interactor = FakeTradeInteractor(price: 200, cash: 1_000)
        let result = run(interactor, [(10, type("2")), (20, { $0.confirmOrder() })])
        XCTAssertEqual(interactor.submittedOrders.first?.shares, 2)
        XCTAssertEqual(result.fills.first?.totalText, "Total $400.00")
        XCTAssertNil(result.fills.first?.note)
    }

    // MARK: - Validation

    func testAmountValidationMessagesBlockSubmitting() {
        let cases: [(keys: String, price: Decimal, cash: Decimal, message: String)] = [
            ("0.99", d("914.22"), 1_000, "Enter at least $1.00."),
            ("1000.01", d("914.22"), 1_000, "That's more than your $1,000.00 buying power."),
            ("1", d("20000"), 1_000, "That amount is too small to buy any of AAPL.")
        ]
        for testCase in cases {
            let interactor = FakeTradeInteractor(price: testCase.price, cash: testCase.cash)
            let result = run(interactor, [
                (10, { $0.selectEntryMode(.amount) }),
                (20, type(testCase.keys)),
                (30, { $0.confirmOrder() })
            ])
            XCTAssertEqual(result.last.validationMessage, testCase.message, testCase.keys)
            XCTAssertFalse(result.last.canSubmit, testCase.keys)
            XCTAssertTrue(interactor.submittedOrders.isEmpty, "\(testCase.keys) must not submit")
        }
    }

    func testAmountEqualToBuyingPowerIsAllowed() {
        let interactor = FakeTradeInteractor(price: d("914.22"), cash: 1_000)
        let result = run(interactor, [
            (10, { $0.selectEntryMode(.amount) }),
            (20, type("1000")),
            (30, { $0.confirmOrder() })
        ])
        XCTAssertNil(result.states.last { $0.quantityText == "$1000" }?.validationMessage)
        XCTAssertEqual(interactor.submittedOrders.first?.shares, d("1.0938"))
        XCTAssertEqual(result.fills.first?.totalText, "Total $999.97")
        XCTAssertEqual(result.fills.first?.note, "You asked for $1,000.00; the leftover $0.03 stays in your cash.")
    }

    // MARK: - Selling by amount

    func testSellAmountAbovePositionValueIsBlockedAndPartialSellIsAllowed() {
        // 0.0547 shares at $200.00 is worth $10.94.
        let interactor = FakeTradeInteractor(price: 200, cash: 1_000, ownedShares: d("0.0547"))
        let result = run(interactor, side: .sell, [
            (10, { $0.selectEntryMode(.amount) }),
            (20, type("11")),
            (30, { $0.handleKeypad(.backspace) }),
            (40, { $0.handleKeypad(.backspace) }),
            (50, type("5")),
            (60, { $0.confirmOrder() })
        ])

        let over = result.states.first { $0.quantityText == "$11" }
        XCTAssertEqual(over?.balanceLabelText, "Your AAPL is worth $10.94")
        XCTAssertEqual(over?.validationMessage, "You own about $10.94 of AAPL. Enter that or less, or tap Sell All.")
        XCTAssertEqual(over?.canSubmit, false)

        let partial = result.last
        XCTAssertEqual(partial.quantityText, "$5")
        XCTAssertEqual(partial.estimateText, "≈ 0.025 shares at $200.00")
        XCTAssertEqual(partial.estimateNote, "Rounded down so you never sell more than your amount. The final count uses the price when you confirm.")
        XCTAssertNil(partial.validationMessage)
        XCTAssertEqual(interactor.submittedOrders.first?.shares, d("0.025"))
        XCTAssertEqual(interactor.submittedOrders.first?.side, .sell)
        XCTAssertEqual(result.fills.first?.detail, "Sold 0.025 shares of AAPL at $200.00")
        XCTAssertNil(result.fills.first?.note, "0.025 x $200.00 is exactly $5.00")
    }

    func testSmallPositionShowsTheSellAllMessage() {
        let interactor = FakeTradeInteractor(price: 200, ownedShares: d("0.0025"))
        let result = run(interactor, side: .sell, [
            (10, { $0.selectEntryMode(.amount) }),
            (20, type("1")),
            (30, { $0.confirmOrder() })
        ])
        XCTAssertEqual(result.last.balanceLabelText, "Your AAPL is worth $0.50")
        XCTAssertEqual(result.last.validationMessage, "Your AAPL is worth less than $1.00. Tap Sell All to sell it.")
        XCTAssertFalse(result.last.canSubmit)
        XCTAssertTrue(result.last.showsSellAll)
        XCTAssertTrue(interactor.submittedOrders.isEmpty)
    }

        func testSellAllFillsTheExactSharesOwnedAndSwitchesToShares() {
        let interactor = FakeTradeInteractor(price: 200, cash: 1_000, ownedShares: d("0.0547"))
        let result = run(interactor, side: .sell, [
            (10, { $0.selectEntryMode(.amount) }),
            (20, type("3")),
            (30, { $0.sellAll() }),
            (40, { $0.confirmOrder() })
        ])

        let filled = result.states.last { $0.quantityText == "0.0547" }
        XCTAssertEqual(filled?.entryMode, .shares)
        XCTAssertEqual(filled?.quantityCaption, "Shares")
        XCTAssertEqual(filled?.balanceLabelText, "Owned 0.0547 shares")
        XCTAssertEqual(filled?.estimatedTotalText, "$10.94")
        XCTAssertEqual(filled?.canSubmit, true)
        XCTAssertEqual(filled?.showsSellAll, true)
        XCTAssertEqual(filled?.sellAllAccessibilityHint, "Fills in all 0.0547 shares you own.")
        XCTAssertEqual(interactor.submittedOrders.first?.shares, d("0.0547"))
        XCTAssertEqual(result.fills.first?.detail, "Sold 0.0547 shares of AAPL at $200.00")
    }

    func testTypingAfterSellAllStartsAFreshCount() {
        let interactor = FakeTradeInteractor(price: 200, ownedShares: d("0.0547"))
        let result = run(interactor, side: .sell, [(10, { $0.sellAll() }), (20, type("0.01"))])
        XCTAssertEqual(result.last.quantityText, "0.01")
    }

    func testSellAllOnlyShowsForMarketSellsWithAPosition() {
        let held = FakeTradeInteractor(ownedShares: 2)
        let limit = run(held, side: .sell, [(10, { $0.selectOrderType(.limit) }), (20, { $0.sellAll() })])
        XCTAssertFalse(limit.last.showsSellAll)
        XCTAssertNil(limit.last.sellAllAccessibilityHint)
        XCTAssertEqual(limit.last.quantityText, "0", "Sell All does nothing on a limit order")

        let none = run(FakeTradeInteractor(), side: .sell, [(10, { $0.sellAll() })])
        XCTAssertFalse(none.last.showsSellAll)
        XCTAssertEqual(none.last.quantityText, "0")

        XCTAssertFalse(run(FakeTradeInteractor(ownedShares: 2), side: .buy, []).last.showsSellAll)
    }

    // MARK: - Mode switching

    func testSwitchingModesClearsWhatWasTyped() {
        let result = run(FakeTradeInteractor(), [
            (10, type("3")),
            (20, { $0.selectEntryMode(.amount) }),
            (30, type("7")),
            (40, { $0.selectEntryMode(.amount) }),
            (50, { $0.selectEntryMode(.shares) })
        ])
        let texts = result.states.map { "\($0.quantityCaption) \($0.quantityText)" }
        XCTAssertEqual(texts, ["Shares 0", "Shares 3", "Amount $0", "Amount $7", "Shares 0"],
                       "Dollars are never read as shares; reselecting the current mode keeps the value")
    }

    func testLimitOrdersAreShareOnly() {
        let result = run(FakeTradeInteractor(), [
            (10, { $0.selectEntryMode(.amount) }),
            (20, type("50")),
            (30, { $0.selectOrderType(.limit) }),
            (40, { $0.selectEntryMode(.amount) }),
            (50, type("2"))
        ])
        let vm = result.last
        XCTAssertEqual(vm.entryMode, .shares)
        XCTAssertFalse(vm.showsEntryModeControl)
        XCTAssertEqual(vm.entryModeNote, "Limit orders use shares.")
        XCTAssertEqual(vm.quantityCaption, "Shares")
        XCTAssertEqual(vm.quantityText, "2", "The $50 was cleared, not read as 50 shares")
        XCTAssertNil(vm.estimateText)
        XCTAssertEqual(vm.limitPriceText, "200.00")

        let backToMarket = run(FakeTradeInteractor(), [
            (10, { $0.selectOrderType(.limit) }),
            (20, { $0.selectOrderType(.market) })
        ]).last
        XCTAssertTrue(backToMarket.showsEntryModeControl)
        XCTAssertNil(backToMarket.entryModeNote)
        XCTAssertEqual(backToMarket.entryMode, .shares)
    }

    // MARK: - Glossary

    func testFractionalSharesExplainerUsesTheTypedAmountAndKeepsTheForm() {
        let interactor = FakeTradeInteractor(price: d("914.22"), cash: 1_000, symbol: "COST")
        let result = run(interactor, symbol: "COST", [
            (10, { $0.selectEntryMode(.amount) }),
            (20, type("50")),
            (30, { $0.didTapInfo(.fractionalShares) }),
            (40, { $0.didTapInfo(.estimatedTotal) }),
            (50, type("5"))
        ])

        XCTAssertEqual(result.router.glossaryRequests.map(\.0), [.fractionalShares, .estimatedTotal])
        let context = result.router.glossaryRequests[0].1
        XCTAssertEqual(context.amount, 50)
        XCTAssertEqual(context.shares, d("0.0546"))
        XCTAssertEqual(
            Glossary.term(.fractionalShares).example(context: context),
            "In this practice account, $50.00 of COST at $914.22 is about 0.0546 of a share. Its value goes up and down with the price."
        )
        XCTAssertEqual(
            Glossary.term(.estimatedTotal).example(context: result.router.glossaryRequests[1].1),
            "0.0546 shares at $914.22 each is an estimated $49.92. If the price moves before the order fills, the final total moves with it."
        )
        XCTAssertEqual(result.states.map(\.quantityText), ["0", "$0", "$5", "$50", "$505"],
                       "Opening an explainer must not emit or reset form state")
        XCTAssertFalse(result.router.didDismiss)
    }
}
