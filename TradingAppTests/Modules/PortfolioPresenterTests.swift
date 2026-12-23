import XCTest
import RxBlocking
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

    // MARK: - Realized gain/loss

    private let apple = Ticker(symbol: "AAPL", name: "Apple Inc.", sector: "Technology", initialPrice: 100, annualDrift: 0.1, annualVolatility: 0.2)
    private let ledgerStart = Date(timeIntervalSince1970: 1_700_000_000)

    private func filled(_ side: TradeSide, _ shares: Decimal, at price: Decimal, minute: Double) -> OrderRecord {
        OrderRecord(id: UUID(), symbol: "AAPL", side: side, shares: shares, price: price, filledAt: ledgerStart.addingTimeInterval(minute * 60))
    }

    private func snapshot(orders: [OrderRecord], price: Decimal = 100) -> PortfolioSnapshotData {
        let quote = Quote(ticker: apple, price: price, openPrice: 100, highPrice: price, lowPrice: 100, volume: 1, timestamp: ledgerStart)
        return PortfolioSnapshotData(
            account: AccountSummary(cash: Decimal(10_000), startingCash: Decimal(10_000), createdAt: ledgerStart),
            positions: [], orders: orders, limitOrders: [], priceAlerts: [],
            quotesBySymbol: ["AAPL": quote]
        )
    }

    func testSellRowsSayMadeLostOrBrokeEvenInWordsAndBuyRowsAreUnchanged() {
        let buy = filled(.buy, 10, at: 100, minute: 1)
        let gain = filled(.sell, 4, at: 110, minute: 2)
        let loss = filled(.sell, 2, at: 95, minute: 3)
        let even = filled(.sell, 1, at: 100, minute: 4)
        let scheduler = TestScheduler(initialClock: 0)
        SharingScheduler.mock(scheduler: scheduler) {
            let disposeBag = DisposeBag()
            let interactor = FakePortfolioInteractor()
            let presenter = PortfolioPresenter(interactor: interactor, router: SpyPortfolioRouter())
            let orders = scheduler.createObserver([PortfolioOrderViewModel].self)
            let summaries = scheduler.createObserver(PortfolioSummaryViewModel.self)
            presenter.ordersDriver.drive(orders).disposed(by: disposeBag)
            presenter.summaryDriver.drive(summaries).disposed(by: disposeBag)

            // Newest first, the way the repository emits the ledger.
            scheduler.scheduleAt(10) { interactor.snapshotSubject.onNext(self.snapshot(orders: [even, loss, gain, buy])) }
            scheduler.start()

            XCTAssertEqual(orders.events.map(\.time), [11])
            let rows = orders.events.compactMap { $0.value.element }.last ?? []
            XCTAssertEqual(rows.map(\.realizedText), ["Broke even", "Lost $10.00 (-5.00%)", "Made $40.00 (+10.00%)", nil])
            XCTAssertEqual(rows.map(\.realizedTone), [.even, .loss, .gain, nil])
            XCTAssertEqual(rows.map(\.accessibilityLabel), [
                "Sold 1 share of AAPL at $100.00 each, $100.00 total. Broke even. \(Formatters.dateTime(even.filledAt))",
                "Sold 2 shares of AAPL at $95.00 each, $190.00 total. Lost $10.00, down 5.00 percent. \(Formatters.dateTime(loss.filledAt))",
                "Sold 4 shares of AAPL at $110.00 each, $440.00 total. Made $40.00, up 10.00 percent. \(Formatters.dateTime(gain.filledAt))",
                "Bought 10 shares of AAPL at $100.00 each, $1,000.00 total. \(Formatters.dateTime(buy.filledAt))"
            ])
            for row in rows {
                XCTAssertFalse(row.accessibilityLabel.contains("+"), "VoiceOver reads words, not signs")
                XCTAssertFalse(row.accessibilityLabel.contains("-"), "VoiceOver reads words, not signs")
            }
            let buyRow = rows[3]
            XCTAssertEqual(buyRow.sideBadgeText, "BUY")
            XCTAssertEqual(buyRow.detailText, "10 shares @ $100.00")
            XCTAssertEqual(buyRow.totalText, "$1,000.00")
            XCTAssertEqual(rows[2].sideBadgeText, "SELL")

            let summary = summaries.events.compactMap { $0.value.element }.last
            XCTAssertEqual(summary?.realizedText, "Realized from sales: +\u{2060}$30.00")
            XCTAssertEqual(summary?.realizedAccessibilityLabel, "Realized from sales, made $30.00")
        }
    }

    func testRealizedSummaryCopyForNoSalesLossAndBreakEven() {
        let buy = filled(.buy, 10, at: 100, minute: 1)
        XCTAssertEqual(PortfolioPresenter.realizedSummaryText(.empty), "Realized from sales: $0.00")
        XCTAssertEqual(PortfolioPresenter.realizedSummaryAccessibilityLabel(.empty), "Realized from sales, $0.00, no sales yet")
        let buysOnly = RealizedGainsCalculator.calculate([buy])
        XCTAssertEqual(PortfolioPresenter.realizedSummaryAccessibilityLabel(buysOnly), "Realized from sales, $0.00, no sales yet")

        let lost = RealizedGainsCalculator.calculate([buy, filled(.sell, 2, at: Decimal(string: "97.45")!, minute: 2)])
        XCTAssertEqual(PortfolioPresenter.realizedSummaryText(lost), "Realized from sales: -\u{2060}$5.10")
        XCTAssertEqual(PortfolioPresenter.realizedSummaryAccessibilityLabel(lost), "Realized from sales, lost $5.10")

        let even = RealizedGainsCalculator.calculate([buy, filled(.sell, 2, at: 100, minute: 2)])
        XCTAssertEqual(PortfolioPresenter.realizedSummaryText(even), "Realized from sales: $0.00")
        XCTAssertEqual(PortfolioPresenter.realizedSummaryAccessibilityLabel(even), "Realized from sales, broke even")
    }

    func testRealizedLineHoldsStillOnPriceTicksAndUpdatesWhenASaleFills() {
        let buy = filled(.buy, 10, at: 100, minute: 1)
        let sell = filled(.sell, 5, at: 120, minute: 2)
        let scheduler = TestScheduler(initialClock: 0)
        SharingScheduler.mock(scheduler: scheduler) {
            let disposeBag = DisposeBag()
            let interactor = FakePortfolioInteractor()
            let presenter = PortfolioPresenter(interactor: interactor, router: SpyPortfolioRouter())
            let summaries = scheduler.createObserver(PortfolioSummaryViewModel.self)
            let orders = scheduler.createObserver([PortfolioOrderViewModel].self)
            presenter.summaryDriver.drive(summaries).disposed(by: disposeBag)
            presenter.ordersDriver.drive(orders).disposed(by: disposeBag)

            scheduler.scheduleAt(10) { interactor.snapshotSubject.onNext(self.snapshot(orders: [buy], price: 110)) }
            scheduler.scheduleAt(20) { interactor.snapshotSubject.onNext(self.snapshot(orders: [buy], price: 130)) }
            scheduler.scheduleAt(30) { interactor.snapshotSubject.onNext(self.snapshot(orders: [sell, buy], price: 120)) }
            scheduler.scheduleAt(40) { interactor.snapshotSubject.onNext(self.snapshot(orders: [sell, buy], price: 90)) }
            scheduler.start()

            XCTAssertEqual(summaries.events.map(\.time), [11, 21, 31, 41])
            XCTAssertEqual(summaries.events.compactMap { $0.value.element?.realizedText }, [
                "Realized from sales: $0.00",
                "Realized from sales: $0.00",
                "Realized from sales: +\u{2060}$100.00",
                "Realized from sales: +\u{2060}$100.00"
            ], "Price moves change unrealized results only")
            let rows = orders.events.compactMap { $0.value.element }
            XCTAssertEqual(rows.map { $0.compactMap(\.realizedText) }, [[], [], ["Made $100.00 (+20.00%)"], ["Made $100.00 (+20.00%)"]])
        }
    }

    func testRealizedReplayRunsOnlyWhenTheLedgerChangesAndMatchesAFullReplay() {
        let buy = filled(.buy, 10, at: 100, minute: 1)
        let sell = filled(.sell, 4, at: 120, minute: 2)
        let loss = filled(.sell, 2, at: 90, minute: 3)
        // Price-only ticks between fills, then a reset back to an empty ledger.
        let sequence: [(time: TestTime, snapshot: PortfolioSnapshotData)] = [
            (10, snapshot(orders: [buy], price: 110)),
            (20, snapshot(orders: [buy], price: 130)),
            (30, snapshot(orders: [sell, buy], price: 120)),
            (40, snapshot(orders: [sell, buy], price: 90)),
            (50, snapshot(orders: [sell, buy], price: 95)),
            (60, snapshot(orders: [loss, sell, buy], price: 90)),
            (70, snapshot(orders: [], price: 90))
        ]
        let scheduler = TestScheduler(initialClock: 0)
        SharingScheduler.mock(scheduler: scheduler) {
            let disposeBag = DisposeBag()
            let interactor = FakePortfolioInteractor()
            var replayed: [(time: TestTime, orders: [OrderRecord])] = []
            let presenter = PortfolioPresenter(
                interactor: interactor,
                router: SpyPortfolioRouter(),
                realizedCalculator: { orders in
                    replayed.append((scheduler.clock, orders))
                    return RealizedGainsCalculator.calculate(orders)
                }
            )
            let summaries = scheduler.createObserver(PortfolioSummaryViewModel.self)
            let orders = scheduler.createObserver([PortfolioOrderViewModel].self)
            presenter.summaryDriver.drive(summaries).disposed(by: disposeBag)
            presenter.ordersDriver.drive(orders).disposed(by: disposeBag)

            for (time, snapshot) in sequence {
                scheduler.scheduleAt(time) { interactor.snapshotSubject.onNext(snapshot) }
            }
            scheduler.start()

            // One replay per ledger change, shared by the summary and the order history.
            XCTAssertEqual(replayed.map(\.time), [10, 30, 60, 70])
            XCTAssertEqual(replayed.map(\.orders), [[buy], [sell, buy], [loss, sell, buy], []])

            // Still one emission per snapshot, each paired with its own ledger's results.
            XCTAssertEqual(summaries.events.map(\.time), sequence.map { $0.time + 1 })
            XCTAssertEqual(orders.events.map(\.time), sequence.map { $0.time + 1 })
            let fullReplays = sequence.map { RealizedGainsCalculator.calculate($0.snapshot.orders) }
            XCTAssertEqual(
                summaries.events.compactMap { $0.value.element?.realizedText },
                fullReplays.map(PortfolioPresenter.realizedSummaryText)
            )
            XCTAssertEqual(
                summaries.events.compactMap { $0.value.element?.realizedAccessibilityLabel },
                fullReplays.map(PortfolioPresenter.realizedSummaryAccessibilityLabel)
            )
            XCTAssertEqual(
                orders.events.compactMap { $0.value.element },
                zip(sequence, fullReplays).map { item, realized in
                    item.snapshot.orders.map { PortfolioPresenter.orderViewModel($0, sale: realized.salesByOrderId[$0.id]) }
                }
            )
            XCTAssertEqual(summaries.events.last?.value.element?.realizedText, "Realized from sales: $0.00", "Reset clears the total")
        }
    }

    func testRealizedInfoTapUsesTheUsersTotalOnceThereIsASale() {
        let buy = filled(.buy, 10, at: 100, minute: 1)
        let sell = filled(.sell, 4, at: 110, minute: 2)
        let scheduler = TestScheduler(initialClock: 0)
        SharingScheduler.mock(scheduler: scheduler) {
            let disposeBag = DisposeBag()
            let interactor = FakePortfolioInteractor()
            let router = SpyPortfolioRouter()
            let presenter = PortfolioPresenter(interactor: interactor, router: router)
            presenter.summaryDriver.drive().disposed(by: disposeBag)

            scheduler.scheduleAt(10) { interactor.snapshotSubject.onNext(self.snapshot(orders: [buy])) }
            scheduler.scheduleAt(20) { presenter.didTapInfo(.realizedVsUnrealized) }
            scheduler.scheduleAt(30) { interactor.snapshotSubject.onNext(self.snapshot(orders: [sell, buy])) }
            scheduler.scheduleAt(40) { presenter.didTapInfo(.realizedVsUnrealized) }
            scheduler.start()

            XCTAssertEqual(router.glossaryRequests.map(\.0), [.realizedVsUnrealized, .realizedVsUnrealized])
            let beforeSale = router.glossaryRequests[0].1
            XCTAssertNil(beforeSale.realizedTotal)
            let term = Glossary.term(.realizedVsUnrealized)
            XCTAssertEqual(term.example(context: beforeSale), term.fallbackExample)

            let afterSale = router.glossaryRequests[1].1
            XCTAssertEqual(afterSale.realizedTotal, 40)
            XCTAssertEqual(
                term.example(context: afterSale),
                "From the shares you've sold in this practice account, you made $40.00 in total. That's realized, so it won't change as prices move. Shares you still own have an unrealized gain or loss that keeps changing."
            )
        }
    }

    func testResetClearsSellRowsAndRealizedTotal() {
        let buy = filled(.buy, 10, at: 100, minute: 1)
        let sell = filled(.sell, 4, at: 110, minute: 2)
        let repository = InMemoryPortfolioRepository(orders: [sell, buy])
        let interactor = PortfolioInteractor(marketSimulator: FakeMarketSimulator(), repository: repository)
        let scheduler = TestScheduler(initialClock: 0)
        SharingScheduler.mock(scheduler: scheduler) {
            let disposeBag = DisposeBag()
            let presenter = PortfolioPresenter(interactor: interactor, router: SpyPortfolioRouter())
            let summaries = scheduler.createObserver(PortfolioSummaryViewModel.self)
            let orders = scheduler.createObserver([PortfolioOrderViewModel].self)
            scheduler.scheduleAt(10) {
                presenter.summaryDriver.drive(summaries).disposed(by: disposeBag)
                presenter.ordersDriver.drive(orders).disposed(by: disposeBag)
            }
            scheduler.scheduleAt(20) {
                _ = repository.resetAccount(startingCash: Decimal(1_000)).subscribe()
            }
            scheduler.start()

            XCTAssertEqual(summaries.events.first?.value.element?.realizedText, "Realized from sales: +\u{2060}$40.00")
            XCTAssertEqual(orders.events.first?.value.element?.first?.realizedText, "Made $40.00 (+10.00%)")

            let lastSummary = summaries.events.last?.value.element
            XCTAssertEqual(lastSummary?.realizedText, "Realized from sales: $0.00")
            XCTAssertEqual(lastSummary?.realizedAccessibilityLabel, "Realized from sales, $0.00, no sales yet")
            XCTAssertEqual(lastSummary?.totalValueText, "$1,000.00")
            XCTAssertEqual(orders.events.last?.value.element, [], "No old sell rows remain")
        }
    }

    func testRowsAndSummaryUpdateLiveAfterAMarketSellAndALimitSellFill() throws {
        let repository = PortfolioRepository(persistenceController: PersistenceController(inMemory: true))
        let simulator = FakeMarketSimulator()
        let interactor = PortfolioInteractor(marketSimulator: simulator, repository: repository)
        let scheduler = TestScheduler(initialClock: 0)
        try SharingScheduler.mock(scheduler: scheduler) {
            let disposeBag = DisposeBag()
            let presenter = PortfolioPresenter(interactor: interactor, router: SpyPortfolioRouter())
            let summaries = scheduler.createObserver(PortfolioSummaryViewModel.self)
            let orders = scheduler.createObserver([PortfolioOrderViewModel].self)
            presenter.summaryDriver.drive(summaries).disposed(by: disposeBag)
            presenter.ordersDriver.drive(orders).disposed(by: disposeBag)

            // Each repository write publishes on main; the Drivers then deliver one virtual tick later.
            var clock = 0
            func settle() {
                clock += 10
                scheduler.advanceTo(clock)
            }
            func latestRealized() -> (summary: String?, rows: [String]) {
                (summaries.events.last?.value.element?.realizedText,
                 orders.events.last?.value.element?.compactMap(\.realizedText) ?? [])
            }
            settle()
            XCTAssertEqual(latestRealized().summary, "Realized from sales: $0.00")

            _ = try repository.executeTrade(TradeRequest(symbol: "AAPL", side: .buy, shares: 10, price: 180)).toBlocking().single()
            settle()
            simulator.emitQuote(symbol: "AAPL", price: 190)
            settle()
            XCTAssertEqual(latestRealized().summary, "Realized from sales: $0.00")
            XCTAssertEqual(latestRealized().rows, [])

            _ = try repository.executeTrade(TradeRequest(symbol: "AAPL", side: .sell, shares: 4, price: 190)).toBlocking().single()
            settle()
            XCTAssertEqual(latestRealized().summary, "Realized from sales: +\u{2060}$40.00")
            XCTAssertEqual(latestRealized().rows, ["Made $40.00 (+5.56%)"])

            let limit = try repository.placeLimitOrder(
                LimitOrderRequest(symbol: "AAPL", side: .sell, shares: 2, limitPrice: 170)
            ).toBlocking().single()
            _ = try repository.fillLimitOrder(id: limit.id, fillPrice: 170).toBlocking().single()
            settle()
            XCTAssertEqual(latestRealized().summary, "Realized from sales: +\u{2060}$20.00")
            XCTAssertEqual(latestRealized().rows, ["Lost $20.00 (-5.56%)", "Made $40.00 (+5.56%)"], "Newest first")
        }
    }

    func testPracticeAccountButtonRoutesToTheSheet() {
        let router = SpyPortfolioRouter()
        let presenter = PortfolioPresenter(interactor: FakePortfolioInteractor(), router: router)
        presenter.didTapPracticeAccount()
        XCTAssertEqual(router.practiceAccountPresentations, 1)
    }
}
