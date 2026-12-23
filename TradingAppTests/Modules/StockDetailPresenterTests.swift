import XCTest
import RxCocoa
import RxRelay
import RxSwift
import RxTest
@testable import TradingApp

private final class FakeStockDetailInteractor: StockDetailInteractorProtocol {
    let tickerValue: Ticker?
    let quoteSubject: BehaviorRelay<Quote>
    let positionSubject = BehaviorRelay<PositionRecord?>(value: nil)
    let alertsSubject = BehaviorRelay<[PriceAlertRecord]>(value: [])
    let candleSubjects: [ChartRange: BehaviorRelay<[Candle]>]
    var deletedAlertIds: [UUID] = []

    init(ticker: Ticker) {
        self.tickerValue = ticker
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        self.quoteSubject = BehaviorRelay(value: Quote(
            ticker: ticker,
            price: Decimal(string: "180.00")!,
            openPrice: Decimal(string: "175.00")!,
            highPrice: Decimal(181),
            lowPrice: Decimal(174),
            volume: 1_000,
            timestamp: now
        ))
        self.candleSubjects = [
            .oneDay: BehaviorRelay(value: [Candle(timestamp: now, open: 175, high: 181, low: 174, close: 180, volume: 100)]),
            .oneWeek: BehaviorRelay(value: [Candle(timestamp: now, open: 170, high: 182, low: 169, close: 180, volume: 200)]),
            .oneMonth: BehaviorRelay(value: [Candle(timestamp: now, open: 160, high: 185, low: 158, close: 180, volume: 300)])
        ]
    }

    var ticker: Ticker? { tickerValue }
    var quote: Observable<Quote> { quoteSubject.asObservable() }
    var position: Observable<PositionRecord?> { positionSubject.asObservable() }
    var alerts: Observable<[PriceAlertRecord]> { alertsSubject.asObservable() }
    func candles(for range: ChartRange) -> Observable<[Candle]> {
        candleSubjects[range]?.asObservable() ?? .just([])
    }
    func deleteAlert(id: UUID) { deletedAlertIds.append(id) }
}

private final class SpyStockDetailRouter: StockDetailRouterProtocol {
    var presentedTrades: [(String, TradeSide)] = []
    var presentedAlertSymbols: [String] = []

    func presentTradeSheet(symbol: String, side: TradeSide) {
        presentedTrades.append((symbol, side))
    }

    func presentPriceAlertSheet(symbol: String) {
        presentedAlertSymbols.append(symbol)
    }

    var glossaryRequests: [(GlossaryKey, GlossaryExampleContext)] = []
    func presentGlossary(_ term: GlossaryKey, context: GlossaryExampleContext) {
        glossaryRequests.append((term, context))
    }
}

final class StockDetailPresenterTests: XCTestCase {

    func testHeaderUpdatesOnScrubAndSnapsBackToLiveQuote() {
        let scheduler = TestScheduler(initialClock: 0)
        let disposeBag = DisposeBag()
        let apple = Ticker(symbol: "AAPL", name: "Apple Inc.", sector: "Technology", initialPrice: 180, annualDrift: 0.1, annualVolatility: 0.2)
        let interactor = FakeStockDetailInteractor(ticker: apple)
        let router = SpyStockDetailRouter()
        let presenter = StockDetailPresenter(
            symbol: "AAPL",
            interactor: interactor,
            router: router,
            throttleScheduler: scheduler
        )

        let headerObserver = scheduler.createObserver(StockDetailHeaderViewModel.self)
        presenter.headerDriver.drive(headerObserver).disposed(by: disposeBag)

        let scrubCandle = Candle(
            timestamp: Date(timeIntervalSince1970: 1_700_000_120),
            open: 175,
            high: 178,
            low: 174,
            close: Decimal(string: "177.50")!,
            volume: 400
        )

        scheduler.scheduleAt(10) {
            presenter.scrub(candle: scrubCandle)
        }
        scheduler.scheduleAt(20) {
            presenter.scrub(candle: nil)
        }
        scheduler.start()

        let headers = headerObserver.events.compactMap { $0.value.element }
        XCTAssertEqual(headers.count, 3)
        XCTAssertEqual(headers[0].priceText, "$180.00")
        XCTAssertEqual(headers[1].priceText, "$177.50")
        XCTAssertTrue(headers[1].statusBadgeText.hasPrefix("Scrub"))
        XCTAssertEqual(headers[2].priceText, "$180.00")
        XCTAssertEqual(headers[2].statusBadgeText, "Simulated · Live")
    }

    func testPositionSummaryAndSellEnabledState() {
        let scheduler = TestScheduler(initialClock: 0)
        let disposeBag = DisposeBag()
        let apple = Ticker(symbol: "AAPL", name: "Apple Inc.", sector: "Technology", initialPrice: 180, annualDrift: 0.1, annualVolatility: 0.2)
        let interactor = FakeStockDetailInteractor(ticker: apple)
        let router = SpyStockDetailRouter()
        let presenter = StockDetailPresenter(
            symbol: "AAPL",
            interactor: interactor,
            router: router,
            throttleScheduler: scheduler
        )

        let summaryObserver = scheduler.createObserver(StockPositionSummaryViewModel?.self)
        let canSellObserver = scheduler.createObserver(Bool.self)
        let sellHintObserver = scheduler.createObserver(String?.self)

        presenter.positionSummaryDriver.drive(summaryObserver).disposed(by: disposeBag)
        presenter.canSellDriver.drive(canSellObserver).disposed(by: disposeBag)
        presenter.sellHintDriver.drive(sellHintObserver).disposed(by: disposeBag)

        scheduler.scheduleAt(10) {
            interactor.positionSubject.accept(PositionRecord(symbol: "AAPL", shares: Decimal(5), avgCost: Decimal(170)))
        }
        scheduler.start()

        XCTAssertNil(summaryObserver.events[0].value.element ?? nil)
        let ownedSummary = summaryObserver.events.last?.value.element ?? nil
        XCTAssertEqual(ownedSummary?.sharesText, "5")
        XCTAssertEqual(ownedSummary?.avgCostText, "$170.00")
        XCTAssertEqual(ownedSummary?.marketValueText, "$900.00")
        XCTAssertEqual(ownedSummary?.totalPnLText, "+$50.00 (+5.88%)")
        XCTAssertEqual(ownedSummary?.isPositive, true)

        XCTAssertEqual(canSellObserver.events.compactMap { $0.value.element }, [false, true])
        XCTAssertEqual(sellHintObserver.events.last?.value.element ?? "non-nil", nil)

        presenter.didTapBuy()
        presenter.didTapSell()
        XCTAssertEqual(router.presentedTrades.count, 2)
        XCTAssertEqual(router.presentedTrades[0].0, "AAPL")
        XCTAssertEqual(router.presentedTrades[0].1, .buy)
        XCTAssertEqual(router.presentedTrades[1].1, .sell)
    }

    func testRangeSwitchUpdatesCandlesDriver() {
        let scheduler = TestScheduler(initialClock: 0)
        let disposeBag = DisposeBag()
        let apple = Ticker(symbol: "AAPL", name: "Apple Inc.", sector: "Technology", initialPrice: 180, annualDrift: 0.1, annualVolatility: 0.2)
        let interactor = FakeStockDetailInteractor(ticker: apple)
        let router = SpyStockDetailRouter()
        let presenter = StockDetailPresenter(
            symbol: "AAPL",
            interactor: interactor,
            router: router,
            throttleScheduler: scheduler
        )

        let candlesObserver = scheduler.createObserver([Candle].self)
        presenter.candlesDriver.drive(candlesObserver).disposed(by: disposeBag)

        scheduler.scheduleAt(200) {
            presenter.selectRange(.oneWeek)
        }
        scheduler.start()

        let emitted = candlesObserver.events.compactMap { $0.value.element }
        XCTAssertEqual(emitted.last?.first?.open, Decimal(170))
    }

    func testInfoTapRoutesAverageCostWithPositionOrFallback() {
        let disposeBag = DisposeBag()
        let apple = Ticker(symbol: "AAPL", name: "Apple Inc.", sector: "Technology", initialPrice: 180, annualDrift: 0.1, annualVolatility: 0.2)
        let interactor = FakeStockDetailInteractor(ticker: apple)
        let router = SpyStockDetailRouter()
        let scheduler = TestScheduler(initialClock: 0)
        // Drivers deliver on the mocked SharingScheduler, so caching and assertions are
        // deterministic and independent of main-queue timing.
        SharingScheduler.mock(scheduler: scheduler) {
            let presenter = StockDetailPresenter(
                symbol: "AAPL",
                interactor: interactor,
                router: router,
                throttleScheduler: scheduler
            )
            presenter.positionSummaryDriver.drive().disposed(by: disposeBag)

            scheduler.scheduleAt(10) { presenter.didTapInfo(.candlestick) }
            scheduler.scheduleAt(20) {
                interactor.positionSubject.accept(PositionRecord(symbol: "AAPL", shares: Decimal(3), avgCost: Decimal(string: "170.50")!))
            }
            scheduler.scheduleAt(30) { presenter.didTapInfo(.averageCost) }
            scheduler.start()

            XCTAssertEqual(router.glossaryRequests.map(\.0), [.candlestick, .averageCost])
            let before = router.glossaryRequests[0].1
            XCTAssertNil(before.shares, "No position yet")
            XCTAssertNil(before.avgCost)
            XCTAssertEqual(before.lastPrice, Decimal(string: "180.00"))

            let context = router.glossaryRequests[1].1
            XCTAssertEqual(context.symbol, "AAPL")
            XCTAssertEqual(context.shares, Decimal(3))
            XCTAssertEqual(context.avgCost, Decimal(string: "170.50"))
            XCTAssertEqual(context.lastPrice, Decimal(string: "180.00"))
        }
    }

    // MARK: - About this stock (#40)

    func testAboutViewModelForAKnownTickerAndInfoTapRoutesVolatility() {
        let scheduler = TestScheduler(initialClock: 0)
        let disposeBag = DisposeBag()
        let tesla = MarketUniverse.allTickers.first { $0.symbol == "TSLA" }!
        let interactor = FakeStockDetailInteractor(ticker: tesla)
        let router = SpyStockDetailRouter()

        SharingScheduler.mock(scheduler: scheduler) {
            let presenter = StockDetailPresenter(
                symbol: "TSLA",
                interactor: interactor,
                router: router,
                throttleScheduler: scheduler
            )
            let aboutObserver = scheduler.createObserver(StockAboutViewModel?.self)
            presenter.aboutDriver.drive(aboutObserver).disposed(by: disposeBag)
            scheduler.scheduleAt(10) { presenter.didTapInfo(.volatility) }
            scheduler.start()

            XCTAssertEqual(aboutObserver.events.count, 2, "One value, then completion")
            XCTAssertEqual(aboutObserver.events.first?.time, 1, "Delivered on the (mocked) main scheduler")
            XCTAssertEqual(aboutObserver.events.first?.value.element ?? nil, StockAboutViewModel(
                title: "About Tesla Inc.",
                description: "Tesla makes electric cars, along with batteries that store energy for homes and businesses, and solar panels.",
                bandTitle: "Bumpier",
                bandLevel: 3,
                explainer: "In this practice market, this price moves more day to day than most.",
                accessibilityLabel: "Price swings: Bumpier"
            ))
        }

        XCTAssertEqual(router.glossaryRequests.map(\.0), [.volatility])
        XCTAssertEqual(router.glossaryRequests.first?.1.symbol, "TSLA")
        XCTAssertTrue(router.presentedTrades.isEmpty)
    }

    func testAboutViewModelPinsCalmerAndModerateBands() {
        let visa = MarketUniverse.allTickers.first { $0.symbol == "V" }!
        XCTAssertEqual(StockDetailPresenter.makeAboutViewModel(for: visa), StockAboutViewModel(
            title: "About Visa Inc.",
            description: "Visa runs a payments network that lets shoppers pay by card and moves the money between the shopper's bank and the store's bank.",
            bandTitle: "Calmer",
            bandLevel: 1,
            explainer: "In this practice market, this price moves less day to day than most.",
            accessibilityLabel: "Price swings: Calmer"
        ))
        let alphabet = MarketUniverse.allTickers.first { $0.symbol == "GOOGL" }!
        let about = StockDetailPresenter.makeAboutViewModel(for: alphabet)
        XCTAssertEqual(about?.title, "About Alphabet Inc.")
        XCTAssertEqual(about?.bandTitle, "Moderate")
        XCTAssertEqual(about?.bandLevel, 2)
        XCTAssertEqual(about?.explainer, "In this practice market, this price moves a medium amount day to day.")
        XCTAssertEqual(about?.accessibilityLabel, "Price swings: Moderate")
    }

    func testAboutCardIsHiddenForAStockWithoutAProfile() {
        let scheduler = TestScheduler(initialClock: 0)
        let disposeBag = DisposeBag()
        let unknown = Ticker(symbol: "ZZZZ", name: "Unlisted Co.", sector: "Other", initialPrice: 10, annualDrift: 0.1, annualVolatility: 0.3)
        let presenter = StockDetailPresenter(
            symbol: "ZZZZ",
            interactor: FakeStockDetailInteractor(ticker: unknown),
            router: SpyStockDetailRouter(),
            throttleScheduler: scheduler
        )
        SharingScheduler.mock(scheduler: scheduler) {
            let aboutObserver = scheduler.createObserver(StockAboutViewModel?.self)
            presenter.aboutDriver.drive(aboutObserver).disposed(by: disposeBag)
            scheduler.start()
            XCTAssertEqual(aboutObserver.events.count, 2)
            let first = aboutObserver.events.first?.value.element
            XCTAssertNotNil(first, "Emits an explicit nil, not nothing")
            XCTAssertNil(first ?? nil)
        }
    }
}
