import XCTest
import RxCocoa
import RxRelay
import RxSwift
import RxTest
@testable import TradingApp

private final class FakeWatchlistInteractor: WatchlistInteractorProtocol {
    let quotesSubject = PublishSubject<[WatchlistQuoteItem]>()
    let universeSubject = BehaviorRelay<[WatchlistUniverseItem]>(value: [])

    var addedSymbols: [String] = []
    var removedSymbols: [String] = []
    var reorderedSymbols: [[String]] = []
    var resetCount = 0

    var watchlistQuotes: Observable<[WatchlistQuoteItem]> { quotesSubject.asObservable() }
    var availableUniverse: Observable<[WatchlistUniverseItem]> { universeSubject.asObservable() }

    func addTicker(symbol: String) { addedSymbols.append(symbol) }
    func removeTicker(symbol: String) { removedSymbols.append(symbol) }
    func reorderTickers(symbols: [String]) { reorderedSymbols.append(symbols) }
    func resetDay() { resetCount += 1 }
}

private final class SpyWatchlistRouter: WatchlistRouterProtocol {
    var selectedSymbols: [String] = []
    var didPresentAddModal = false

    func showStockDetail(for symbol: String) {
        selectedSymbols.append(symbol)
    }

    func presentAddTickerModal(presenter: WatchlistPresenterProtocol) {
        didPresentAddModal = true
    }
}

final class WatchlistPresenterTests: XCTestCase {

    func testRowsEmitFormattedPricesColorsAndPriceDirectionOnEachTick() {
        let scheduler = TestScheduler(initialClock: 0)
        let disposeBag = DisposeBag()
        let interactor = FakeWatchlistInteractor()
        let router = SpyWatchlistRouter()
        let presenter = WatchlistPresenter(interactor: interactor, router: router)

        let observer = scheduler.createObserver([WatchlistRowViewModel].self)
        presenter.rowsDriver
            .drive(observer)
            .disposed(by: disposeBag)

        let apple = Ticker(
            symbol: "AAPL",
            name: "Apple Inc.",
            sector: "Technology",
            initialPrice: Decimal(100),
            annualDrift: 0.1,
            annualVolatility: 0.2
        )

        let t0 = Date(timeIntervalSince1970: 1_700_000_000)
        let q1 = Quote(ticker: apple, price: Decimal(string: "100.00")!, openPrice: Decimal(string: "100.00")!, highPrice: Decimal(100), lowPrice: Decimal(100), volume: 100, timestamp: t0)
        let q2 = Quote(ticker: apple, price: Decimal(string: "102.50")!, openPrice: Decimal(string: "100.00")!, highPrice: Decimal(102.5), lowPrice: Decimal(100), volume: 200, timestamp: t0)
        let q3 = Quote(ticker: apple, price: Decimal(string: "99.00")!, openPrice: Decimal(string: "100.00")!, highPrice: Decimal(102.5), lowPrice: Decimal(99), volume: 300, timestamp: t0)

        scheduler.scheduleAt(10) {
            interactor.quotesSubject.onNext([WatchlistQuoteItem(ticker: apple, quote: q1, sparklineCloses: [100])])
        }
        scheduler.scheduleAt(20) {
            interactor.quotesSubject.onNext([WatchlistQuoteItem(ticker: apple, quote: q2, sparklineCloses: [100, 102.5])])
        }
        scheduler.scheduleAt(30) {
            interactor.quotesSubject.onNext([WatchlistQuoteItem(ticker: apple, quote: q3, sparklineCloses: [100, 102.5, 99])])
        }

        scheduler.start()

        let emittedRows = observer.events.compactMap { $0.value.element?.first }
        XCTAssertEqual(emittedRows.count, 3)

        XCTAssertEqual(emittedRows[0].priceText, "$100.00")
        XCTAssertEqual(emittedRows[0].changePercentText, "0.00%")
        XCTAssertEqual(emittedRows[0].priceDirection, .unchanged)

        XCTAssertEqual(emittedRows[1].priceText, "$102.50")
        XCTAssertEqual(emittedRows[1].changePercentText, "+2.50%")
        XCTAssertTrue(emittedRows[1].isPositive)
        XCTAssertEqual(emittedRows[1].priceDirection, .up)

        XCTAssertEqual(emittedRows[2].priceText, "$99.00")
        XCTAssertEqual(emittedRows[2].changePercentText, "-1.00%")
        XCTAssertFalse(emittedRows[2].isPositive)
        XCTAssertEqual(emittedRows[2].priceDirection, .down)
    }

    func testEmptyDriverAndSearchFiltering() {
        let scheduler = TestScheduler(initialClock: 0)
        let disposeBag = DisposeBag()
        let interactor = FakeWatchlistInteractor()
        let router = SpyWatchlistRouter()
        let presenter = WatchlistPresenter(interactor: interactor, router: router)

        let emptyObserver = scheduler.createObserver(Bool.self)
        presenter.isEmptyDriver.drive(emptyObserver).disposed(by: disposeBag)

        let universeObserver = scheduler.createObserver([WatchlistUniverseItem].self)
        presenter.universeItemsDriver.drive(universeObserver).disposed(by: disposeBag)

        interactor.universeSubject.accept([
            WatchlistUniverseItem(symbol: "AAPL", name: "Apple Inc.", sector: "Technology", isInWatchlist: true),
            WatchlistUniverseItem(symbol: "JPM", name: "JPMorgan Chase", sector: "Financials", isInWatchlist: false)
        ])

        scheduler.scheduleAt(10) {
            interactor.quotesSubject.onNext([])
        }
        scheduler.scheduleAt(20) {
            presenter.updateSearchQuery("jpm")
        }

        scheduler.start()

        XCTAssertEqual(emptyObserver.events.compactMap { $0.value.element }, [true])
        XCTAssertEqual(universeObserver.events.last?.value.element?.map(\.symbol), ["JPM"])

        presenter.didSelectTicker(symbol: "AAPL")
        presenter.didTapAddButton()
        presenter.didAddTicker(symbol: "JPM")
        presenter.didRemoveTicker(symbol: "AAPL")
        presenter.didPullToRefresh()

        XCTAssertEqual(router.selectedSymbols, ["AAPL"])
        XCTAssertTrue(router.didPresentAddModal)
        XCTAssertEqual(interactor.addedSymbols, ["JPM"])
        XCTAssertEqual(interactor.removedSymbols, ["AAPL"])
        XCTAssertEqual(interactor.resetCount, 1)
    }
}
