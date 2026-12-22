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
    var nextSubmitResult: Single<OrderRecord>

    init(
        price: Decimal = Decimal(string: "200.00")!,
        cash: Decimal = Decimal(1_000),
        ownedShares: Decimal = Decimal.zero
    ) {
        let ticker = Ticker(symbol: "AAPL", name: "Apple Inc.", sector: "Tech", initialPrice: price, annualDrift: 0.1, annualVolatility: 0.2)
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
        self.positionRelay = BehaviorRelay(value: ownedShares > .zero ? PositionRecord(symbol: "AAPL", shares: ownedShares, avgCost: price) : nil)
        self.nextSubmitResult = .just(OrderRecord(id: UUID(), symbol: "AAPL", side: .buy, shares: Decimal(2), price: price, filledAt: now))
    }

    var quote: Observable<Quote> { quoteRelay.asObservable() }
    var account: Observable<AccountSummary> { accountRelay.asObservable() }
    var position: Observable<PositionRecord?> { positionRelay.asObservable() }
    func submitOrder(side: TradeSide, shares: Decimal, price: Decimal) -> Single<OrderRecord> {
        nextSubmitResult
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
