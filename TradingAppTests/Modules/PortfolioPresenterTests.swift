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

    var glossaryRequests: [(GlossaryKey, GlossaryExampleContext)] = []
    func presentGlossary(_ term: GlossaryKey, context: GlossaryExampleContext) {
        glossaryRequests.append((term, context))
    }

    var practiceAccountPresentations = 0
    func presentPracticeAccount() {
        practiceAccountPresentations += 1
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

    func testInfoTapRoutesKeyWithLivePortfolioContext() {
        let scheduler = TestScheduler(initialClock: 0)
        // Drivers deliver on the mocked SharingScheduler, so caching and assertions are
        // deterministic and independent of main-queue timing.
        SharingScheduler.mock(scheduler: scheduler) {
            let disposeBag = DisposeBag()
            let interactor = FakePortfolioInteractor()
            let router = SpyPortfolioRouter()
            let presenter = PortfolioPresenter(interactor: interactor, router: router)
            let summaryObserver = scheduler.createObserver(PortfolioSummaryViewModel.self)
            presenter.summaryDriver.drive(summaryObserver).disposed(by: disposeBag)

            let apple = Ticker(symbol: "AAPL", name: "Apple Inc.", sector: "Tech", initialPrice: 100, annualDrift: 0.1, annualVolatility: 0.2)
            let now = Date(timeIntervalSince1970: 1_700_000_000)
            let quote = Quote(ticker: apple, price: Decimal(110), openPrice: 100, highPrice: 110, lowPrice: 100, volume: 100, timestamp: now)

            scheduler.scheduleAt(5) { presenter.didTapInfo(.portfolioValue) }
            scheduler.scheduleAt(10) {
                interactor.snapshotSubject.onNext(PortfolioSnapshotData(
                    account: AccountSummary(cash: Decimal(9_000), startingCash: Decimal(10_000), createdAt: now),
                    positions: [PositionRecord(symbol: "AAPL", shares: Decimal(10), avgCost: Decimal(100))],
                    orders: [],
                    limitOrders: [],
                    priceAlerts: [],
                    quotesBySymbol: ["AAPL": quote]
                ))
            }
            scheduler.scheduleAt(20) { presenter.didTapInfo(.totalReturn) }
            scheduler.scheduleAt(30) { presenter.didTapInfo(.positionGainLoss) }
            scheduler.start()

            XCTAssertEqual(router.glossaryRequests.map(\.0), [.portfolioValue, .totalReturn, .positionGainLoss])
            XCTAssertEqual(router.glossaryRequests[0].1, .empty, "Before any data arrives, examples fall back")

            let context = router.glossaryRequests[1].1
            XCTAssertEqual(context.cash, Decimal(9_000))
            XCTAssertEqual(context.equity, Decimal(10_100))
            XCTAssertEqual(context.startingCash, Decimal(10_000))
            XCTAssertEqual(context.symbol, "AAPL")
            XCTAssertEqual(context.avgCost, Decimal(100))
            XCTAssertEqual(context.lastPrice, Decimal(110))
            XCTAssertEqual(
                Glossary.term(.totalReturn).example(context: context),
                "You started with $10,000.00 and now have $10,100.00. That's a total return of +$100.00 (+1.00%)."
            )
        }
    }

    func testAllocationDriverIsThrottledDistinctAndFormatted() {
        // 1 virtual tick = 1 ms, so the 1 s throttle window is 1,000 ticks.
        let scheduler = TestScheduler(initialClock: 0, resolution: 0.001)
        SharingScheduler.mock(scheduler: scheduler) {
            let disposeBag = DisposeBag()
            let interactor = FakePortfolioInteractor()
            let presenter = PortfolioPresenter(interactor: interactor, router: SpyPortfolioRouter())
            let observer = scheduler.createObserver(PortfolioAllocationViewModel.self)
            presenter.allocationDriver.drive(observer).disposed(by: disposeBag)

            let apple = Ticker(symbol: "AAPL", name: "Apple Inc.", sector: "Technology", initialPrice: 100, annualDrift: 0.1, annualVolatility: 0.2)
            let now = Date(timeIntervalSince1970: 1_700_000_000)
            let account = AccountSummary(cash: Decimal(9_000), startingCash: Decimal(10_000), createdAt: now)
            func snapshot(price: Decimal?, positions: [PositionRecord]) -> PortfolioSnapshotData {
                let quotes = price.map { ["AAPL": Quote(ticker: apple, price: $0, openPrice: 100, highPrice: $0, lowPrice: 100, volume: 1, timestamp: now)] } ?? [:]
                return PortfolioSnapshotData(account: account, positions: positions, orders: [], limitOrders: [], priceAlerts: [], quotesBySymbol: quotes)
            }
            let held = [PositionRecord(symbol: "AAPL", shares: Decimal(10), avgCost: Decimal(100))]

            scheduler.scheduleAt(1_000) { interactor.snapshotSubject.onNext(snapshot(price: 110, positions: held)) }
            // Two 500 ms-style ticks inside the window: only the latest one is shown, at the window's end.
            scheduler.scheduleAt(1_500) { interactor.snapshotSubject.onNext(snapshot(price: 120, positions: held)) }
            scheduler.scheduleAt(1_900) { interactor.snapshotSubject.onNext(snapshot(price: 130, positions: held)) }
            // Same numbers again later: dropped by distinctUntilChanged.
            scheduler.scheduleAt(4_000) { interactor.snapshotSubject.onNext(snapshot(price: 130, positions: held)) }
            scheduler.scheduleAt(6_000) { interactor.snapshotSubject.onNext(snapshot(price: nil, positions: [])) }
            scheduler.start()

            let events = observer.events.compactMap { event in event.value.element.map { (event.time, $0) } }
            // The Driver's hop to main adds one virtual tick. 1,900 lands inside the window, so its
            // value waits for the window to close at 2,001 instead of slipping out early.
            XCTAssertEqual(events.map(\.0), [1_001, 2_001, 6_001])

            let first = events[0].1
            XCTAssertEqual(first.slices.map(\.name), ["Technology", "Cash"])
            XCTAssertEqual(first.slices.map(\.percentText), ["11%", "89%"])
            XCTAssertEqual(first.slices.map(\.valueText), ["$1,100.00", "$9,000.00"])
            XCTAssertEqual(first.slices.map(\.swatch), [.viz3, .viz5])
            XCTAssertEqual(first.slices[0].accessibilityLabel, "Technology, 11 percent, $1,100.00")
            XCTAssertEqual(first.barAccessibilityValue, "Technology 11 percent, Cash 89 percent")
            XCTAssertEqual(first.insightText, AllocationInsight.singleSector(name: "Technology").message)

            XCTAssertEqual(PortfolioPresenter.allocationThrottle, .milliseconds(1_000))
            let throttled = events[1].1
            XCTAssertEqual(throttled.slices.map(\.percentText), ["13%", "87%"], "Latest tick in the window wins")
            XCTAssertEqual(throttled.slices[0].valueText, "$1,300.00")

            let allCash = events[2].1
            XCTAssertEqual(allCash.slices.map(\.name), ["Cash"])
            XCTAssertEqual(allCash.slices.map(\.percent), [100])
            XCTAssertEqual(allCash.insightText, "You're all in cash. Buy a stock to see how your portfolio is spread.")

            for vm in events.map(\.1) {
                XCTAssertEqual(vm.slices.map(\.percent).reduce(0, +), 100)
            }
        }
    }

    func testAllocationViewModelShowsTinySlicesAsLessThanOnePercent() {
        let vm = PortfolioPresenter.allocationViewModel(slices: [
            AllocationSlice(name: "Media", isCash: false, value: 9_990, percent: 100),
            AllocationSlice(name: "Cash", isCash: true, value: 4, percent: 0)
        ])
        XCTAssertEqual(vm.slices.map(\.percentText), ["100%", "<1%"])
        XCTAssertEqual(vm.slices[1].accessibilityLabel, "Cash, less than 1 percent, $4.00")
        XCTAssertEqual(vm.barAccessibilityValue, "Media 100 percent, Cash less than 1 percent")
        XCTAssertEqual(vm.slices.map(\.swatch), [.viz8, .viz5])
    }

    func testEverySectorInTheUniverseHasItsOwnColor() {
        let sectors = Set(MarketUniverse.allTickers.map(\.sector))
        let swatches = sectors.map {
            PortfolioPresenter.swatch(for: AllocationSlice(name: $0, isCash: false, value: 1, percent: 1))
        }
        XCTAssertEqual(Set(swatches).count, sectors.count, "Sectors must not share a color")
        XCTAssertFalse(swatches.contains(.viz5), "Grey is reserved for Cash")
        XCTAssertFalse(swatches.contains(.viz7), "Teal is reserved for Other")
    }

    func testResetRestartsEquityCurveAndRecomputesReturnAndMixAgainstNewStartingCash() {
        // 1 virtual tick = 1 ms, so the allocation throttle (1 s) is 1,000 ticks.
        let scheduler = TestScheduler(initialClock: 0, resolution: 0.001)
        SharingScheduler.mock(scheduler: scheduler) {
            let disposeBag = DisposeBag()
            let interactor = FakePortfolioInteractor()
            let presenter = PortfolioPresenter(interactor: interactor, router: SpyPortfolioRouter())
            let summaryObserver = scheduler.createObserver(PortfolioSummaryViewModel.self)
            let allocationObserver = scheduler.createObserver(PortfolioAllocationViewModel.self)
            presenter.summaryDriver.drive(summaryObserver).disposed(by: disposeBag)
            presenter.allocationDriver.drive(allocationObserver).disposed(by: disposeBag)

            let apple = Ticker(symbol: "AAPL", name: "Apple Inc.", sector: "Technology", initialPrice: 100, annualDrift: 0.1, annualVolatility: 0.2)
            let oldStart = Date(timeIntervalSince1970: 1_700_000_000)
            let newStart = oldStart.addingTimeInterval(86_400)
            let oldAccount = AccountSummary(cash: Decimal(9_000), startingCash: Decimal(10_000), createdAt: oldStart)
            let newAccount = AccountSummary(cash: Decimal(1_000), startingCash: Decimal(1_000), createdAt: newStart)
            let held = [PositionRecord(symbol: "AAPL", shares: Decimal(10), avgCost: Decimal(100))]
            func snapshot(_ account: AccountSummary, _ positions: [PositionRecord], price: Decimal) -> PortfolioSnapshotData {
                let quote = Quote(ticker: apple, price: price, openPrice: 100, highPrice: price, lowPrice: 100, volume: 1, timestamp: oldStart)
                return PortfolioSnapshotData(account: account, positions: positions, orders: [], limitOrders: [], priceAlerts: [], quotesBySymbol: ["AAPL": quote])
            }

            scheduler.scheduleAt(1_000) { interactor.snapshotSubject.onNext(snapshot(oldAccount, held, price: 110)) }
            scheduler.scheduleAt(1_500) { interactor.snapshotSubject.onNext(snapshot(oldAccount, held, price: 120)) }
            // The repository empties positions before it publishes the new account, so one
            // snapshot still carries the old account with no positions.
            scheduler.scheduleAt(3_000) { interactor.snapshotSubject.onNext(snapshot(oldAccount, [], price: 120)) }
            scheduler.scheduleAt(3_001) { interactor.snapshotSubject.onNext(snapshot(newAccount, [], price: 120)) }
            scheduler.scheduleAt(3_500) { interactor.snapshotSubject.onNext(snapshot(newAccount, [], price: 121)) }
            scheduler.start()

            let summaries = summaryObserver.events.compactMap { $0.value.element }
            XCTAssertEqual(summaries.count, 5)
            XCTAssertEqual(summaries[1].equitySeries, [10_000, 10_100, 10_200])
            XCTAssertEqual(summaries[1].totalPnLText, "+$200.00 (+2.00%)")

            let afterReset = summaries[3]
            XCTAssertEqual(afterReset.equitySeries, [1_000, 1_000], "History restarts from the new starting cash, no cliff")
            XCTAssertEqual(afterReset.totalValueText, "$1,000.00")
            XCTAssertEqual(afterReset.totalPnLText, "$0.00 (0.00%)")
            XCTAssertTrue(afterReset.isPositive)
            XCTAssertEqual(afterReset.cashText, "$1,000.00")
            XCTAssertEqual(summaries[4].equitySeries, [1_000, 1_000], "Unchanged equity adds no new points")
            XCTAssertFalse(summaries[4].equitySeries.contains(10_200))

            let mix = allocationObserver.events.compactMap { $0.value.element }
            let latest = mix.last
            XCTAssertEqual(latest?.slices.map(\.name), ["Cash"])
            XCTAssertEqual(latest?.slices.map(\.percentText), ["100%"])
            XCTAssertEqual(latest?.slices.map(\.valueText), ["$1,000.00"])
            XCTAssertEqual(latest?.barAccessibilityValue, "Cash 100 percent")
        }
    }

    func testEquityCurveIsCappedAndKeepsItsHistoryWithinOneAccount() {
        let scheduler = TestScheduler(initialClock: 0)
        SharingScheduler.mock(scheduler: scheduler) {
            let disposeBag = DisposeBag()
            let interactor = FakePortfolioInteractor()
            let presenter = PortfolioPresenter(interactor: interactor, router: SpyPortfolioRouter())
            let observer = scheduler.createObserver(PortfolioSummaryViewModel.self)
            presenter.summaryDriver.drive(observer).disposed(by: disposeBag)

            let apple = Ticker(symbol: "AAPL", name: "Apple Inc.", sector: "Technology", initialPrice: 100, annualDrift: 0.1, annualVolatility: 0.2)
            let now = Date(timeIntervalSince1970: 1_700_000_000)
            let account = AccountSummary(cash: Decimal(9_000), startingCash: Decimal(10_000), createdAt: now)
            for tick in 1...120 {
                scheduler.scheduleAt(tick * 10) {
                    let price = Decimal(100 + tick)
                    let quote = Quote(ticker: apple, price: price, openPrice: 100, highPrice: price, lowPrice: 100, volume: 1, timestamp: now)
                    interactor.snapshotSubject.onNext(PortfolioSnapshotData(
                        account: account,
                        positions: [PositionRecord(symbol: "AAPL", shares: Decimal(10), avgCost: Decimal(100))],
                        orders: [], limitOrders: [], priceAlerts: [],
                        quotesBySymbol: ["AAPL": quote]
                    ))
                }
            }
            scheduler.start()

            let last = observer.events.compactMap { $0.value.element }.last
            XCTAssertEqual(last?.equitySeries.count, PortfolioPresenter.equityHistoryLimit)
            // Tick 120: $9,000 cash + 10 shares at $220.
            XCTAssertEqual(last?.equitySeries.last, 11_200)
            XCTAssertEqual(last?.equitySeries.first, 10_310, "The oldest points drop off first")
        }
    }

    func testPracticeAccountButtonRoutesToTheSheet() {
        let router = SpyPortfolioRouter()
        let presenter = PortfolioPresenter(interactor: FakePortfolioInteractor(), router: router)
        presenter.didTapPracticeAccount()
        XCTAssertEqual(router.practiceAccountPresentations, 1)
    }
}
