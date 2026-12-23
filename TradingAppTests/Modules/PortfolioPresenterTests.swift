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
                startPrices: [:],
                quotesBySymbol: ["AAPL": quote],
                dayStartedAt: .distantPast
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
                startPrices: [:],
                quotesBySymbol: ["AAPL": quote],
                dayStartedAt: .distantPast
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
                    startPrices: [:],
                    quotesBySymbol: ["AAPL": quote],
                    dayStartedAt: .distantPast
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
                return PortfolioSnapshotData(account: account, positions: positions, orders: [], limitOrders: [], priceAlerts: [], startPrices: [:], quotesBySymbol: quotes, dayStartedAt: .distantPast)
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
                return PortfolioSnapshotData(account: account, positions: positions, orders: [], limitOrders: [], priceAlerts: [], startPrices: [:], quotesBySymbol: ["AAPL": quote], dayStartedAt: .distantPast)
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
                        startPrices: [:],
                        quotesBySymbol: ["AAPL": quote],
                        dayStartedAt: .distantPast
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
            startPrices: [:],
            quotesBySymbol: ["AAPL": quote],
            dayStartedAt: .distantPast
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

    // MARK: - Today's change

    private let dayStart = Date(timeIntervalSince1970: 1_700_000_000)
    /// The 10 AAPL held since before today. One record, so price-only snapshots share a ledger.
    private let heldSinceYesterday = OrderRecord(
        id: UUID(), symbol: "AAPL", side: .buy, shares: 10, price: 90,
        filledAt: Date(timeIntervalSince1970: 1_700_000_000 - 3_600)
    )

    /// 10 AAPL bought before today at $90, $9,000 cash, and a quote at `price` with today's `open`.
    private func todaySnapshot(
        price: Decimal,
        open: Decimal = 100,
        dayStartedAt: Date? = nil,
        positions: [PositionRecord]? = nil,
        orders: [OrderRecord]? = nil
    ) -> PortfolioSnapshotData {
        let quote = Quote(ticker: apple, price: price, openPrice: open, highPrice: price, lowPrice: open, volume: 1, timestamp: dayStart)
        return PortfolioSnapshotData(
            account: AccountSummary(cash: 9_000, startingCash: 10_000, createdAt: dayStart.addingTimeInterval(-86_400)),
            positions: positions ?? [PositionRecord(symbol: "AAPL", shares: 10, avgCost: 90)],
            orders: orders ?? [heldSinceYesterday],
            limitOrders: [], priceAlerts: [],
            startPrices: [:],
            quotesBySymbol: ["AAPL": quote],
            dayStartedAt: dayStartedAt ?? dayStart
        )
    }

    func testTodayCopyForUpDownAndNoChangeIsInWords() {
        XCTAssertEqual(PortfolioPresenter.todayChangeText(amount: Decimal(string: "12.34")!, percent: Decimal(string: "0.0052")!), "Up $12.34 (+0.52%)")
        XCTAssertEqual(PortfolioPresenter.todayChangeText(amount: Decimal(string: "-3.1")!, percent: Decimal(string: "-0.0013")!), "Down $3.10 (-0.13%)")
        XCTAssertEqual(PortfolioPresenter.todayChangeText(amount: 0, percent: 0), "No change")
        XCTAssertEqual(PortfolioPresenter.todayChangeText(amount: Decimal(string: "0.004")!, percent: Decimal(string: "0.00001")!), "No change", "Judged on cents")

        XCTAssertEqual(PortfolioPresenter.spokenChange(amount: Decimal(string: "2.4")!, percent: Decimal(string: "0.012")!), "up $2.40, 1.20 percent")
        XCTAssertEqual(PortfolioPresenter.spokenChange(amount: Decimal(string: "-3.1")!, percent: Decimal(string: "-0.0013")!), "down $3.10, 0.13 percent")
        XCTAssertEqual(PortfolioPresenter.spokenChange(amount: Decimal(string: "-0.001")!, percent: Decimal(string: "-0.00001")!), "no change")

        let copy = ["Up $12.34 (+0.52%)", "Down $3.10 (-0.13%)", "No change", "Today", "Since you bought",
                    "Today, up $2.40, 1.20 percent", "Today, no change", "Total return, down $3.10, 0.13 percent"]
        for text in copy {
            XCTAssertEqual(CopyGuard.violations(in: text), [], text)
        }
    }

    func testTodayLineAndRowsUpdateLiveAndRebaseWhenANewDayStarts() {
        let scheduler = TestScheduler(initialClock: 0)
        SharingScheduler.mock(scheduler: scheduler) {
            let disposeBag = DisposeBag()
            let interactor = FakePortfolioInteractor()
            let presenter = PortfolioPresenter(interactor: interactor, router: SpyPortfolioRouter())
            let summaries = scheduler.createObserver(PortfolioSummaryViewModel.self)
            let positions = scheduler.createObserver([PortfolioPositionViewModel].self)
            presenter.summaryDriver.drive(summaries).disposed(by: disposeBag)
            presenter.positionsDriver.drive(positions).disposed(by: disposeBag)

            let newDay = dayStart.addingTimeInterval(7_200)
            scheduler.scheduleAt(10) { interactor.snapshotSubject.onNext(self.todaySnapshot(price: 102)) }
            scheduler.scheduleAt(20) { interactor.snapshotSubject.onNext(self.todaySnapshot(price: 97)) }
            scheduler.scheduleAt(30) { interactor.snapshotSubject.onNext(self.todaySnapshot(price: 100)) }
            // Pull-to-refresh: the new day and its opens arrive together.
            scheduler.scheduleAt(40) { interactor.snapshotSubject.onNext(self.todaySnapshot(price: 104, open: 104, dayStartedAt: newDay)) }
            scheduler.scheduleAt(50) { interactor.snapshotSubject.onNext(self.todaySnapshot(price: 105, open: 104, dayStartedAt: newDay)) }
            scheduler.start()

            XCTAssertEqual(summaries.events.map(\.time), [11, 21, 31, 41, 51])
            let header = summaries.events.compactMap { $0.value.element }
            XCTAssertEqual(header.map(\.todayText), [
                "Up $20.00 (+2.00%)", "Down $30.00 (-3.00%)", "No change", "No change", "Up $10.00 (+0.96%)"
            ])
            XCTAssertEqual(header.map(\.todayTone), [.gain, .loss, .even, .even, .gain])
            XCTAssertEqual(header.map(\.todayAccessibilityLabel), [
                "Today, up $20.00, 2.00 percent",
                "Today, down $30.00, 3.00 percent",
                "Today, no change",
                "Today, no change",
                "Today, up $10.00, 0.96 percent"
            ])
            XCTAssertEqual(header[0].totalPnLText, "+$20.00 (+0.20%)", "Total return is still measured from the start")
            XCTAssertEqual(header[0].totalReturnAccessibilityLabel, "Total return, up $20.00, 0.20 percent")
            XCTAssertEqual(header[1].totalReturnAccessibilityLabel, "Total return, down $30.00, 0.30 percent")

            let rows = positions.events.compactMap { $0.value.element?.first }
            XCTAssertEqual(rows.map(\.todayText), header.map(\.todayText), "One position: the row matches the header")
            XCTAssertEqual(rows.map(\.todayTone), [.gain, .loss, .even, .even, .gain])
            XCTAssertEqual(rows[0].pnlText, "+$120.00 (+13.33%)", "Since-purchase gain is unchanged")
            XCTAssertEqual(rows.map(\.accessibilityLabel), [
                "AAPL, 10 shares, market value $1,020.00. Today, up $20.00, 2.00 percent. Since you bought, up $120.00, 13.33 percent.",
                "AAPL, 10 shares, market value $970.00. Today, down $30.00, 3.00 percent. Since you bought, up $70.00, 7.78 percent.",
                "AAPL, 10 shares, market value $1,000.00. Today, no change. Since you bought, up $100.00, 11.11 percent.",
                "AAPL, 10 shares, market value $1,040.00. Today, no change. Since you bought, up $140.00, 15.56 percent.",
                "AAPL, 10 shares, market value $1,050.00. Today, up $10.00, 0.96 percent. Since you bought, up $150.00, 16.67 percent."
            ])
            for label in rows.map(\.accessibilityLabel) + header.compactMap(\.todayAccessibilityLabel) + header.map(\.totalReturnAccessibilityLabel) {
                XCTAssertFalse(label.contains("+"), "VoiceOver reads words, not signs: \(label)")
                XCTAssertFalse(label.contains("-"), "VoiceOver reads words, not signs: \(label)")
            }
        }
    }

    func testTodayLineIsHiddenWithNoHoldingsAndRowsWithoutAQuoteHaveNoTodayFigure() {
        let scheduler = TestScheduler(initialClock: 0)
        SharingScheduler.mock(scheduler: scheduler) {
            let disposeBag = DisposeBag()
            let interactor = FakePortfolioInteractor()
            let presenter = PortfolioPresenter(interactor: interactor, router: SpyPortfolioRouter())
            let summaries = scheduler.createObserver(PortfolioSummaryViewModel.self)
            let positions = scheduler.createObserver([PortfolioPositionViewModel].self)
            presenter.summaryDriver.drive(summaries).disposed(by: disposeBag)
            presenter.positionsDriver.drive(positions).disposed(by: disposeBag)

            let msft = PositionRecord(symbol: "MSFT", shares: 1, avgCost: 400)
            scheduler.scheduleAt(10) { interactor.snapshotSubject.onNext(self.todaySnapshot(price: 102, positions: [], orders: [])) }
            scheduler.scheduleAt(20) { interactor.snapshotSubject.onNext(self.todaySnapshot(price: 102, positions: [msft], orders: [])) }
            scheduler.start()

            let header = summaries.events.compactMap { $0.value.element }
            XCTAssertNil(header[0].todayText, "All cash: no \"$0.00\" line")
            XCTAssertNil(header[0].todayAccessibilityLabel)
            XCTAssertNil(header[1].todayText, "No quote for the only holding: nothing to measure")

            let row = positions.events.compactMap { $0.value.element?.first }.last
            XCTAssertNil(row?.todayText)
            XCTAssertEqual(row?.accessibilityLabel, "MSFT, 1 share, market value $400.00. Since you bought, no change.")
        }
    }

    func testDayReferencesReplayOnlyWhenTheLedgerHoldingsOrDayChange() {
        let buyToday = OrderRecord(id: UUID(), symbol: "AAPL", side: .buy, shares: 10, price: 103, filledAt: dayStart.addingTimeInterval(60))
        let yesterday = heldSinceYesterday
        let twenty = [PositionRecord(symbol: "AAPL", shares: 20, avgCost: Decimal(string: "96.5")!)]
        let newDay = dayStart.addingTimeInterval(7_200)
        let sequence: [(time: TestTime, snapshot: PortfolioSnapshotData)] = [
            (10, todaySnapshot(price: 102)),
            (20, todaySnapshot(price: 101)),
            (30, todaySnapshot(price: 103, positions: twenty, orders: [buyToday, yesterday])),
            (40, todaySnapshot(price: 104, positions: twenty, orders: [buyToday, yesterday])),
            (50, todaySnapshot(price: 104, open: 104, dayStartedAt: newDay, positions: twenty, orders: [buyToday, yesterday])),
            (60, todaySnapshot(price: 106, open: 104, dayStartedAt: newDay, positions: twenty, orders: [buyToday, yesterday]))
        ]
        let scheduler = TestScheduler(initialClock: 0)
        SharingScheduler.mock(scheduler: scheduler) {
            let disposeBag = DisposeBag()
            let interactor = FakePortfolioInteractor()
            var replays: [TestTime] = []
            let presenter = PortfolioPresenter(
                interactor: interactor,
                router: SpyPortfolioRouter(),
                dayReferenceCalculator: { positions, orders, dayStartedAt, opens in
                    replays.append(scheduler.clock)
                    return DayChangeCalculator.referencePrices(positions: positions, orders: orders, dayStartedAt: dayStartedAt, openPrices: opens)
                }
            )
            let summaries = scheduler.createObserver(PortfolioSummaryViewModel.self)
            let positions = scheduler.createObserver([PortfolioPositionViewModel].self)
            presenter.summaryDriver.drive(summaries).disposed(by: disposeBag)
            presenter.positionsDriver.drive(positions).disposed(by: disposeBag)

            for (time, snapshot) in sequence {
                scheduler.scheduleAt(time) { interactor.snapshotSubject.onNext(snapshot) }
            }
            scheduler.start()

            // One replay shared by the header and the rows, and none on a plain price tick.
            XCTAssertEqual(replays, [10, 30, 50])
            XCTAssertEqual(summaries.events.compactMap { $0.value.element?.todayText }, [
                "Up $20.00 (+2.00%)",
                "Up $10.00 (+1.00%)",
                // 10 from the $100 open and 10 from the $103 fill: a $101.50 reference.
                "Up $30.00 (+1.48%)",
                "Up $50.00 (+2.46%)",
                "No change",
                "Up $40.00 (+1.92%)"
            ])
            // Each snapshot gets the same numbers a fresh calculation would give.
            let expected = sequence.map { item -> String? in
                let snapshot = item.snapshot
                let opens = snapshot.quotesBySymbol.mapValues(\.openPrice)
                let change = DayChangeCalculator.change(
                    positions: snapshot.positions,
                    referencePrices: DayChangeCalculator.referencePrices(
                        positions: snapshot.positions, orders: snapshot.orders,
                        dayStartedAt: snapshot.dayStartedAt, openPrices: opens
                    ),
                    prices: snapshot.quotesBySymbol.mapValues(\.price)
                )
                return PortfolioPresenter.todayChangeText(amount: change.total, percent: change.percent)
            }
            XCTAssertEqual(positions.events.compactMap { $0.value.element?.first?.todayText }, expected)
        }
    }

    func testTodaysChangeInfoTapUsesTheUsersOwnPosition() {
        let scheduler = TestScheduler(initialClock: 0)
        SharingScheduler.mock(scheduler: scheduler) {
            let disposeBag = DisposeBag()
            let interactor = FakePortfolioInteractor()
            let router = SpyPortfolioRouter()
            let presenter = PortfolioPresenter(interactor: interactor, router: router)
            presenter.summaryDriver.drive().disposed(by: disposeBag)

            scheduler.scheduleAt(5) { presenter.didTapInfo(.todaysChange) }
            scheduler.scheduleAt(10) { interactor.snapshotSubject.onNext(self.todaySnapshot(price: 102)) }
            scheduler.scheduleAt(20) { presenter.didTapInfo(.todaysChange) }
            scheduler.start()

            let term = Glossary.term(.todaysChange)
            XCTAssertEqual(router.glossaryRequests.map(\.0), [.todaysChange, .todaysChange])
            XCTAssertEqual(term.example(context: router.glossaryRequests[0].1), term.fallbackExample)
            let context = router.glossaryRequests[1].1
            XCTAssertEqual(context.dayReferencePrice, 100)
            XCTAssertEqual(
                term.example(context: context),
                "Today's change for your 10 shares of AAPL is measured from $100.00 a share. At $102.00 now, that's +$20.00 (+2.00%) today."
            )
        }
    }

    func testAfterAPracticeResetTheTodayLineHidesAndANewBuyCountsFromItsFillPrice() throws {
        let repository = PortfolioRepository(persistenceController: PersistenceController(inMemory: true))
        let simulator = FakeMarketSimulator()
        let interactor = PortfolioInteractor(marketSimulator: simulator, repository: repository)
        let scheduler = TestScheduler(initialClock: 0)
        try SharingScheduler.mock(scheduler: scheduler) {
            let disposeBag = DisposeBag()
            let presenter = PortfolioPresenter(interactor: interactor, router: SpyPortfolioRouter())
            let summaries = scheduler.createObserver(PortfolioSummaryViewModel.self)
            let positions = scheduler.createObserver([PortfolioPositionViewModel].self)
            presenter.summaryDriver.drive(summaries).disposed(by: disposeBag)
            presenter.positionsDriver.drive(positions).disposed(by: disposeBag)

            var clock = 0
            func settle() {
                clock += 10
                scheduler.advanceTo(clock)
            }
            func latest() -> (header: String?, row: String?) {
                (summaries.events.last?.value.element?.todayText,
                 positions.events.last?.value.element?.first?.todayText)
            }
            func buy(_ shares: Decimal, at price: Decimal) throws {
                _ = try repository.executeTrade(TradeRequest(symbol: "AAPL", side: .buy, shares: shares, price: price)).toBlocking().single()
            }

            // AAPL opened the day at $170 and is $180 now.
            simulator.emitQuote(symbol: "AAPL", price: 180, openPrice: 170)
            settle()
            XCTAssertNil(latest().header, "Nothing held yet")

            try buy(10, at: 180)
            settle()
            XCTAssertEqual(latest().header, "No change", "Counted from the $180 fill, not the $170 open")
            XCTAssertEqual(latest().row, "No change")
            simulator.emitQuote(symbol: "AAPL", price: 183)
            settle()
            XCTAssertEqual(latest().header, "Up $30.00 (+1.67%)")
            XCTAssertEqual(latest().row, "Up $30.00 (+1.67%)")

            _ = try repository.resetAccount(startingCash: 1_000).toBlocking().single()
            settle()
            XCTAssertNil(latest().header, "After a reset there's nothing held, so the line hides")
            XCTAssertEqual(summaries.events.last?.value.element?.totalValueText, "$1,000.00")

            try buy(2, at: 183)
            settle()
            XCTAssertEqual(latest().header, "No change", "The new buy counts from its fill price")
            simulator.emitQuote(symbol: "AAPL", price: 185)
            settle()
            XCTAssertEqual(latest().header, "Up $4.00 (+1.09%)")

            // Pull-to-refresh on the Watchlist re-bases right away, without a relaunch.
            // A fixed time just after the last fill, taken from the ledger rather than the clock.
            let lastFill = try XCTUnwrap(try repository.orders.toBlocking().first()?.first).filledAt
            simulator.startNewDay(at: lastFill.addingTimeInterval(1))
            settle()
            XCTAssertEqual(latest().header, "No change")
            XCTAssertEqual(latest().row, "No change")
            simulator.emitQuote(symbol: "AAPL", price: 184)
            settle()
            XCTAssertEqual(latest().header, "Down $2.00 (-0.54%)")
        }
    }

    func testEverySnapshotThroughABuyAPartialSellAndASellAllIsConsistent() throws {
        let repository = PortfolioRepository(persistenceController: PersistenceController(inMemory: true))
        let simulator = FakeMarketSimulator()
        let interactor = PortfolioInteractor(marketSimulator: simulator, repository: repository)
        let scheduler = TestScheduler(initialClock: 0)
        try SharingScheduler.mock(scheduler: scheduler) {
            let disposeBag = DisposeBag()
            let presenter = PortfolioPresenter(interactor: interactor, router: SpyPortfolioRouter())
            let summaries = scheduler.createObserver(PortfolioSummaryViewModel.self)
            let positions = scheduler.createObserver([PortfolioPositionViewModel].self)
            presenter.summaryDriver.drive(summaries).disposed(by: disposeBag)
            presenter.positionsDriver.drive(positions).disposed(by: disposeBag)

            var clock = 0
            func settle() {
                clock += 10
                scheduler.advanceTo(clock)
            }
            func trade(_ side: TradeSide, _ shares: Decimal) throws {
                _ = try repository.executeTrade(TradeRequest(symbol: "AAPL", side: side, shares: shares, price: 180)).toBlocking().single()
                settle()
            }

            // AAPL opened at $170 and every trade fills at the current $180, so at no point is
            // there a gain or loss: the account stays at $10,000 and today shows "No change".
            simulator.emitQuote(symbol: "AAPL", price: 180, openPrice: 170)
            settle()
            try trade(.buy, 10)
            try trade(.sell, 4)
            try trade(.sell, 6)

            let header = summaries.events.compactMap { $0.value.element }
            XCTAssertEqual(header.first?.todayText, nil)
            XCTAssertEqual(header.last?.todayText, nil, "Sold out: nothing held")
            XCTAssertTrue(header.contains { $0.todayText == "No change" })
            for (index, summary) in header.enumerated() {
                XCTAssertTrue(
                    summary.todayText == nil || summary.todayText == "No change",
                    "Event \(index) showed \(summary.todayText ?? "nil")"
                )
                XCTAssertEqual(summary.totalValueText, "$10,000.00", "Event \(index)")
                XCTAssertEqual(summary.totalPnLText, "$0.00 (0.00%)", "Event \(index)")
                XCTAssertEqual(Set(summary.equitySeries), [10_000], "Event \(index): no spike in the equity curve")
            }

            let rows = positions.events.compactMap { $0.value.element }
            XCTAssertEqual(rows.map { $0.map(\.sharesAndCostText) }.filter { !$0.isEmpty }.first, ["10 shares · Avg $180.00"])
            XCTAssertEqual(rows.last, [])
            for (index, list) in rows.enumerated() {
                for row in list {
                    XCTAssertEqual(row.todayText, "No change", "Event \(index): \(row.sharesAndCostText)")
                    XCTAssertEqual(row.pnlText, "$0.00 (0.00%)", "Event \(index)")
                }
            }
        }
    }

    func testTodaysChangeExampleUsesTheLargestHolding() {
        let scheduler = TestScheduler(initialClock: 0)
        SharingScheduler.mock(scheduler: scheduler) {
            let disposeBag = DisposeBag()
            let interactor = FakePortfolioInteractor()
            let router = SpyPortfolioRouter()
            let presenter = PortfolioPresenter(interactor: interactor, router: router)
            presenter.summaryDriver.drive().disposed(by: disposeBag)

            let msft = Ticker(symbol: "MSFT", name: "Microsoft Corp.", sector: "Technology", initialPrice: 400, annualDrift: 0.1, annualVolatility: 0.2)
            let base = todaySnapshot(price: 102)
            let snapshot = PortfolioSnapshotData(
                account: base.account,
                // AAPL sorts first, but MSFT is worth more ($4,040 vs. $1,020).
                positions: base.positions + [PositionRecord(symbol: "MSFT", shares: 10, avgCost: 390)],
                orders: base.orders, limitOrders: [], priceAlerts: [],
                startPrices: [:],
                quotesBySymbol: base.quotesBySymbol.merging([
                    "MSFT": Quote(ticker: msft, price: 404, openPrice: 400, highPrice: 404, lowPrice: 400, volume: 1, timestamp: dayStart)
                ]) { $1 },
                dayStartedAt: dayStart
            )
            scheduler.scheduleAt(10) { interactor.snapshotSubject.onNext(snapshot) }
            scheduler.scheduleAt(20) { presenter.didTapInfo(.todaysChange) }
            scheduler.start()

            let context = router.glossaryRequests.first?.1
            XCTAssertEqual(context?.symbol, "MSFT")
            XCTAssertEqual(
                context.map { Glossary.term(.todaysChange).example(context: $0) },
                "Today's change for your 10 shares of MSFT is measured from $400.00 a share. At $404.00 now, that's +$40.00 (+1.00%) today."
            )
        }
    }

    func testPracticeAccountButtonRoutesToTheSheet() {
        let router = SpyPortfolioRouter()
        let presenter = PortfolioPresenter(interactor: FakePortfolioInteractor(), router: router)
        presenter.didTapPracticeAccount()
        XCTAssertEqual(router.practiceAccountPresentations, 1)
    }

    // MARK: - Equal-weight comparison

    private let msft = Ticker(symbol: "MSFT", name: "Microsoft Corp.", sector: "Technology", initialPrice: 200, annualDrift: 0.1, annualVolatility: 0.2)

    /// AAPL and MSFT at `aapl` and `msft`, with the given account, holdings and start prices.
    private func comparisonSnapshot(
        aapl: Decimal,
        msft msftPrice: Decimal,
        account: AccountSummary,
        positions: [PositionRecord],
        startPrices: [String: Decimal]
    ) -> PortfolioSnapshotData {
        func quote(_ ticker: Ticker, _ price: Decimal) -> Quote {
            Quote(ticker: ticker, price: price, openPrice: price, highPrice: price, lowPrice: price, volume: 1, timestamp: ledgerStart)
        }
        return PortfolioSnapshotData(
            account: account, positions: positions, orders: [], limitOrders: [], priceAlerts: [],
            startPrices: startPrices,
            quotesBySymbol: ["AAPL": quote(apple, aapl), "MSFT": quote(msft, msftPrice)],
            dayStartedAt: ledgerStart
        )
    }

    private func comparison(
        actual: String, label: String, reference: String, spokenActual: String, spokenReference: String
    ) -> EqualWeightComparisonViewModel {
        EqualWeightComparisonViewModel(
            values: .init(actualText: actual, referenceLabel: label, referenceText: reference),
            message: EqualWeightCopy.explainer,
            accessibilityLabel: "If you'd spread it evenly. Your portfolio, \(spokenActual). \(label), \(spokenReference). "
                + EqualWeightCopy.explainer
        )
    }

    func testEqualWeightCardShowsBothValuesLiveFollowsAResetAndShowsTheEmptyState() {
        let scheduler = TestScheduler(initialClock: 0)
        SharingScheduler.mock(scheduler: scheduler) {
            let disposeBag = DisposeBag()
            let interactor = FakePortfolioInteractor()
            let presenter = PortfolioPresenter(interactor: interactor, router: SpyPortfolioRouter())
            let cards = scheduler.createObserver(EqualWeightComparisonViewModel.self)
            let summaries = scheduler.createObserver(PortfolioSummaryViewModel.self)
            presenter.equalWeightDriver.drive(cards).disposed(by: disposeBag)
            presenter.summaryDriver.drive(summaries).disposed(by: disposeBag)

            let account = AccountSummary(cash: 9_000, startingCash: 10_000, createdAt: ledgerStart)
            let held = [PositionRecord(symbol: "AAPL", shares: 10, avgCost: 100)]
            let started: [String: Decimal] = ["AAPL": 100, "MSFT": 200]
            let resetAccount = AccountSummary(cash: 1_000, startingCash: 1_000, createdAt: ledgerStart.addingTimeInterval(3_600))
            let events: [(TestTime, PortfolioSnapshotData)] = [
                // $10,000 split: $5,000 of AAPL (50 shares at $100) and $5,000 of MSFT (25 at $200).
                // At $110 and $180: 5,500 + 4,500 = $10,000.00. Actual: 9,000 + 10 × 110 = $10,100.00.
                (10, comparisonSnapshot(aapl: 110, msft: 180, account: account, positions: held, startPrices: started)),
                // A tick: 50 × 120 + 25 × 180 = $10,500.00; actual 9,000 + 1,200 = $10,200.00.
                (20, comparisonSnapshot(aapl: 120, msft: 180, account: account, positions: held, startPrices: started)),
                // The same values again: no new card.
                (25, comparisonSnapshot(aapl: 120, msft: 180, account: account, positions: held, startPrices: started)),
                // Reset to $1,000 at today's prices: the reference starts over at exactly $1,000.00.
                (30, comparisonSnapshot(aapl: 120, msft: 180, account: resetAccount, positions: [], startPrices: ["AAPL": 120, "MSFT": 180])),
                // MSFT then rises to $270: 500 / 120 × 120 + 500 / 180 × 270 = 500 + 750 = $1,250.00.
                (40, comparisonSnapshot(aapl: 120, msft: 270, account: resetAccount, positions: [], startPrices: ["AAPL": 120, "MSFT": 180])),
                // An account from before start prices were saved.
                (50, comparisonSnapshot(aapl: 120, msft: 270, account: account, positions: held, startPrices: [:]))
            ]
            for (time, snapshot) in events {
                scheduler.scheduleAt(time) { interactor.snapshotSubject.onNext(snapshot) }
            }
            scheduler.start()

            let all = "Spread across all 2 stocks"
            // Drivers deliver one tick after each snapshot, on the mocked main scheduler; the
            // repeated values at 25 produce no card.
            XCTAssertEqual(cards.events, [
                .next(11, comparison(actual: "$10,100.00", label: all, reference: "$10,000.00",
                                     spokenActual: "10100 dollars", spokenReference: "10000 dollars")),
                .next(21, comparison(actual: "$10,200.00", label: all, reference: "$10,500.00",
                                     spokenActual: "10200 dollars", spokenReference: "10500 dollars")),
                .next(31, comparison(actual: "$1,000.00", label: all, reference: "$1,000.00",
                                     spokenActual: "1000 dollars", spokenReference: "1000 dollars")),
                .next(41, comparison(actual: "$1,000.00", label: all, reference: "$1,250.00",
                                     spokenActual: "1000 dollars", spokenReference: "1250 dollars")),
                .next(51, EqualWeightComparisonViewModel(
                    values: nil,
                    message: "This account started before start-day prices were saved, so there's nothing to compare yet. The comparison starts with your next practice account.",
                    accessibilityLabel: "If you'd spread it evenly. This account started before start-day prices were saved, so there's nothing to compare yet. The comparison starts with your next practice account."
                ))
            ])

            // "Your portfolio" is the same number as the total above it, at every snapshot.
            let totals = summaries.events.compactMap { event in event.value.element.map { (event.time, $0.totalValueText) } }
            for event in cards.events {
                guard let actual = event.value.element?.values?.actualText else { continue }
                XCTAssertEqual(totals.last { $0.0 == event.time }?.1, actual, "At \(event.time)")
            }
        }
    }

    func testEqualWeightCardSaysHowManyStocksAPartialSplitUsesAndWhenThereAreNoPrices() {
        let account = AccountSummary(cash: 10_000, startingCash: 10_000, createdAt: ledgerStart)
        // NVDA has a start price but no current quote, so the split is over AAPL and MSFT only.
        let partial = PortfolioPresenter.equalWeightViewModel(for: comparisonSnapshot(
            aapl: 100, msft: 200, account: account, positions: [], startPrices: ["AAPL": 100, "MSFT": 200, "NVDA": 130]
        ))
        XCTAssertEqual(partial.values?.referenceLabel, "Spread across 2 stocks", "Never \"all\" for a partial split")
        XCTAssertEqual(partial.values?.referenceText, "$10,000.00")

        let one = PortfolioPresenter.equalWeightViewModel(for: comparisonSnapshot(
            aapl: 100, msft: 200, account: account, positions: [], startPrices: ["AAPL": 100]
        ))
        XCTAssertEqual(one.values?.referenceLabel, "Spread across 1 stock")

        let unpriced = PortfolioPresenter.equalWeightViewModel(for: comparisonSnapshot(
            aapl: 100, msft: 200, account: account, positions: [], startPrices: ["NVDA": 130]
        ))
        XCTAssertNil(unpriced.values)
        XCTAssertEqual(unpriced.message, "There are no current practice-market prices to compare with right now.")
        XCTAssertEqual(unpriced.accessibilityLabel, "If you'd spread it evenly. There are no current practice-market prices to compare with right now.")
    }

    func testEqualWeightInfoTapRoutesTheTermWithTheUsersOwnNumbers() {
        let scheduler = TestScheduler(initialClock: 0)
        SharingScheduler.mock(scheduler: scheduler) {
            let disposeBag = DisposeBag()
            let interactor = FakePortfolioInteractor()
            let router = SpyPortfolioRouter()
            let presenter = PortfolioPresenter(interactor: interactor, router: router)
            presenter.equalWeightDriver.drive(onNext: { _ in }).disposed(by: disposeBag)

            let account = AccountSummary(cash: 9_000, startingCash: 10_000, createdAt: ledgerStart)
            let snapshot = comparisonSnapshot(
                aapl: 110, msft: 180, account: account,
                positions: [PositionRecord(symbol: "AAPL", shares: 10, avgCost: 100)],
                startPrices: ["AAPL": 100, "MSFT": 200]
            )
            scheduler.scheduleAt(10) { interactor.snapshotSubject.onNext(snapshot) }
            scheduler.scheduleAt(20) { presenter.didTapInfo(.equalWeightComparison) }
            scheduler.start()

            XCTAssertEqual(router.glossaryRequests.map(\.0), [.equalWeightComparison])
            let context = router.glossaryRequests.first?.1
            XCTAssertEqual(context?.equalWeight, EqualWeightReference(value: 10_000, symbolCount: 2))
            XCTAssertEqual(
                context.map { Glossary.term(.equalWeightComparison).example(context: $0) },
                "Your account started with $10,000.00. Split equally across 2 practice-market stocks that day and held, it would be worth $10,000.00 now. Your portfolio is worth $10,100.00."
            )
        }
    }

    func testEqualWeightCopyIsPinnedPlainAndNeverRanksTheTwoValues() {
        XCTAssertEqual(EqualWeightCopy.title, "If you'd spread it evenly")
        XCTAssertEqual(EqualWeightCopy.actualLabel, "Your portfolio")
        XCTAssertEqual(EqualWeightCopy.referenceLabel(symbolCount: 14, recordedCount: 14), "Spread across all 14 stocks")
        XCTAssertEqual(EqualWeightCopy.referenceLabel(symbolCount: 13, recordedCount: 14), "Spread across 13 stocks")
        XCTAssertEqual(
            EqualWeightCopy.explainer,
            "What your starting balance would be worth now if it had been split equally across every practice-market stock on the day this account started."
        )
        XCTAssertEqual(
            EqualWeightCopy.noStartPrices,
            "This account started before start-day prices were saved, so there's nothing to compare yet. The comparison starts with your next practice account."
        )
        XCTAssertEqual(EqualWeightCopy.noCurrentPrices, "There are no current practice-market prices to compare with right now.")
        XCTAssertTrue(EqualWeightCopy.explainer.contains("practice-market"))

        let account = AccountSummary(cash: 10_000, startingCash: 10_000, createdAt: ledgerStart)
        let cards = [
            ["AAPL": Decimal(100), "MSFT": 200], ["AAPL": 100, "MSFT": 200, "NVDA": 130], ["AAPL": 100], ["NVDA": 130], [:]
        ].map {
            PortfolioPresenter.equalWeightViewModel(for: comparisonSnapshot(aapl: 150, msft: 150, account: account, positions: [], startPrices: $0))
        }
        var texts = [EqualWeightCopy.title, EqualWeightCopy.actualLabel]
        for card in cards {
            texts += [card.message, card.accessibilityLabel, card.values?.referenceLabel ?? ""]
        }
        for text in texts {
            XCTAssertEqual(CopyGuard.violations(in: text, alsoBanning: ["real money", "will be", "ahead", "better", "worse"]), [], text)
        }
    }
}
