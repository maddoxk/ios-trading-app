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
    func dismiss() { didDismiss = true }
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
}
