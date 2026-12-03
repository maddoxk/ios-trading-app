import XCTest
import RxCocoa
import RxRelay
import RxSwift
import RxTest
@testable import TradingApp

private final class FakePortfolioInteractor: PortfolioInteractorProtocol {
    let snapshotSubject = PublishSubject<PortfolioSnapshotData>()
    var portfolioSnapshot: Observable<PortfolioSnapshotData> { snapshotSubject.asObservable() }
    var cancelledLimitIds: [UUID] = []
    var deletedAlertIds: [UUID] = []

    func cancelLimitOrder(id: UUID) -> Single<Void> {
        cancelledLimitIds.append(id)
        return .just(())
    }

    func deletePriceAlert(id: UUID) {
        deletedAlertIds.append(id)
    }
}

private final class SpyPortfolioRouter: PortfolioRouterProtocol {
    var selectedSymbols: [String] = []
    var switchedToWatchlist = false

    func showStockDetail(for symbol: String) {
        selectedSymbols.append(symbol)
    }

    func switchToWatchlistTab() {
        switchedToWatchlist = true
    }
}

final class PortfolioPresenterTests: XCTestCase {

    func testSummaryPositionsAndOrdersUpdateOnLiveTicks() {
        let scheduler = TestScheduler(initialClock: 0)
        let disposeBag = DisposeBag()
        let interactor = FakePortfolioInteractor()
        let router = SpyPortfolioRouter()
        let presenter = PortfolioPresenter(interactor: interactor, router: router)

        let summaryObserver = scheduler.createObserver(PortfolioSummaryViewModel.self)
        let positionsObserver = scheduler.createObserver([PortfolioPositionViewModel].self)
        let ordersObserver = scheduler.createObserver([PortfolioOrderViewModel].self)

        presenter.summaryDriver.drive(summaryObserver).disposed(by: disposeBag)
        presenter.positionsDriver.drive(positionsObserver).disposed(by: disposeBag)
        presenter.ordersDriver.drive(ordersObserver).disposed(by: disposeBag)

        let apple = Ticker(symbol: "AAPL", name: "Apple Inc.", sector: "Tech", initialPrice: 100, annualDrift: 0.1, annualVolatility: 0.2)
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let account = AccountSummary(cash: Decimal(9_000), startingCash: Decimal(10_000), createdAt: now)
        let position = PositionRecord(symbol: "AAPL", shares: Decimal(10), avgCost: Decimal(100))
        let order = OrderRecord(id: UUID(), symbol: "AAPL", side: .buy, shares: Decimal(10), price: Decimal(100), filledAt: now)

        scheduler.scheduleAt(10) {
            let quote = Quote(ticker: apple, price: Decimal(110), openPrice: 100, highPrice: 110, lowPrice: 100, volume: 100, timestamp: now)
            interactor.snapshotSubject.onNext(PortfolioSnapshotData(
                account: account,
                positions: [position],
                orders: [order],
                limitOrders: [],
                priceAlerts: [],
                quotesBySymbol: ["AAPL": quote]
            ))
        }
        scheduler.scheduleAt(20) {
            let quote = Quote(ticker: apple, price: Decimal(95), openPrice: 100, highPrice: 110, lowPrice: 95, volume: 200, timestamp: now)
            interactor.snapshotSubject.onNext(PortfolioSnapshotData(
                account: account,
                positions: [position],
                orders: [order],
                limitOrders: [],
                priceAlerts: [],
                quotesBySymbol: ["AAPL": quote]
            ))
        }
        scheduler.start()

        let summaries = summaryObserver.events.compactMap { $0.value.element }
        XCTAssertEqual(summaries.count, 2)
        XCTAssertEqual(summaries[0].totalValueText, "$10,100.00")
        XCTAssertEqual(summaries[0].totalPnLText, "+$100.00 (+1.00%)")
        XCTAssertTrue(summaries[0].isPositive)

        XCTAssertEqual(summaries[1].totalValueText, "$9,950.00")
        XCTAssertEqual(summaries[1].totalPnLText, "-$50.00 (-0.50%)")
        XCTAssertFalse(summaries[1].isPositive)

        let posLists = positionsObserver.events.compactMap { $0.value.element }
        XCTAssertEqual(posLists[0].first?.marketValueText, "$1,100.00")
        XCTAssertEqual(posLists[0].first?.pnlText, "+$100.00 (+10.00%)")

        let orderLists = ordersObserver.events.compactMap { $0.value.element }
        XCTAssertEqual(orderLists[0].first?.sideBadgeText, "BUY")
        XCTAssertEqual(orderLists[0].first?.totalText, "$1,000.00")

        presenter.didSelectPosition(symbol: "AAPL")
        presenter.didTapBrowseWatchlist()
        XCTAssertEqual(router.selectedSymbols, ["AAPL"])
        XCTAssertTrue(router.switchedToWatchlist)
    }
}
