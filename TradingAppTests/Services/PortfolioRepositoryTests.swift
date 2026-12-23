import CoreData
import XCTest
import RxBlocking
import RxSwift
@testable import TradingApp

final class PortfolioRepositoryTests: XCTestCase {

    func testInitialAccountSeededWithTenThousandDollars() throws {
        let persistence = PersistenceController(inMemory: true)
        let repository = PortfolioRepository(persistenceController: persistence)

        let account = try repository.account.toBlocking().first()
        XCTAssertEqual(account?.cash, Decimal(10_000))
        XCTAssertEqual(account?.startingCash, Decimal(10_000))
    }

    func testBuyAndSellLifecycleUpdatesPositionsOrdersAndAccountAtomically() throws {
        let persistence = PersistenceController(inMemory: true)
        let repository = PortfolioRepository(persistenceController: persistence)

        // Buy 4 AAPL @ $100 -> cash $9,600, avgCost $100
        let firstBuy = try repository.executeTrade(
            TradeRequest(symbol: "AAPL", side: .buy, shares: Decimal(4), price: Decimal(100))
        ).toBlocking().single()
        XCTAssertEqual(firstBuy.side, .buy)
        XCTAssertEqual(firstBuy.shares, Decimal(4))

        // Buy 4 more AAPL @ $150 -> cash $9,000, shares 8, avgCost $125
        _ = try repository.executeTrade(
            TradeRequest(symbol: "AAPL", side: .buy, shares: Decimal(4), price: Decimal(150))
        ).toBlocking().single()

        var account = try repository.account.toBlocking().first()
        var positions = try repository.positions.toBlocking().first() ?? []
        var orders = try repository.orders.toBlocking().first() ?? []
        XCTAssertEqual(account?.cash, Decimal(9_000))
        XCTAssertEqual(positions.count, 1)
        XCTAssertEqual(positions[0].shares, Decimal(8))
        XCTAssertEqual(positions[0].avgCost, Decimal(125))
        XCTAssertEqual(orders.count, 2)

        // Sell 3 AAPL @ $160 -> cash $9,480, shares 5, avgCost stays $125
        _ = try repository.executeTrade(
            TradeRequest(symbol: "AAPL", side: .sell, shares: Decimal(3), price: Decimal(160))
        ).toBlocking().single()

        account = try repository.account.toBlocking().first()
        positions = try repository.positions.toBlocking().first() ?? []
        XCTAssertEqual(account?.cash, Decimal(9_480))
        XCTAssertEqual(positions[0].shares, Decimal(5))
        XCTAssertEqual(positions[0].avgCost, Decimal(125))

        // Sell remaining 5 AAPL @ $160 -> cash $10,280, Position deleted, all 4 Orders preserved
        _ = try repository.executeTrade(
            TradeRequest(symbol: "AAPL", side: .sell, shares: Decimal(5), price: Decimal(160))
        ).toBlocking().single()

        account = try repository.account.toBlocking().first()
        positions = try repository.positions.toBlocking().first() ?? []
        orders = try repository.orders.toBlocking().first() ?? []
        XCTAssertEqual(account?.cash, Decimal(10_280))
        XCTAssertTrue(positions.isEmpty)
        XCTAssertEqual(orders.count, 4)
    }

    func testFailedTradeRollsBackWithoutMutatingAccountOrOrders() throws {
        let persistence = PersistenceController(inMemory: true)
        let repository = PortfolioRepository(persistenceController: persistence)

        do {
            _ = try repository.executeTrade(
                TradeRequest(symbol: "AAPL", side: .buy, shares: Decimal(100), price: Decimal(200))
            ).toBlocking().single()
            XCTFail("Expected insufficient buying power error")
        } catch let error as TradeError {
            XCTAssertEqual(
                error,
                .insufficientBuyingPower(required: Decimal(20_000), available: Decimal(10_000))
            )
        }

        let account = try repository.account.toBlocking().first()
        let orders = try repository.orders.toBlocking().first() ?? []
        let positions = try repository.positions.toBlocking().first() ?? []
        XCTAssertEqual(account?.cash, Decimal(10_000))
        XCTAssertTrue(orders.isEmpty)
        XCTAssertTrue(positions.isEmpty)
    }

    func testWatchlistAddRemoveAndSeed() throws {
        let persistence = PersistenceController(inMemory: true)
        let repository = PortfolioRepository(persistenceController: persistence)
        repository.seedInitialWatchlistIfNeeded(defaultSymbols: ["AAPL", "MSFT"])

        var list = try repository.watchlist.toBlocking().first() ?? []
        XCTAssertEqual(list.map(\.symbol), ["AAPL", "MSFT"])

        repository.addToWatchlist(symbol: "NVDA")
        let addExp = expectation(description: "Watchlist updated")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { addExp.fulfill() }
        wait(for: [addExp], timeout: 1.0)

        list = try repository.watchlist.toBlocking().first() ?? []
        XCTAssertEqual(list.map(\.symbol), ["AAPL", "MSFT", "NVDA"])

        repository.removeFromWatchlist(symbol: "MSFT")
        let removeExp = expectation(description: "Watchlist removed")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { removeExp.fulfill() }
        wait(for: [removeExp], timeout: 1.0)

        list = try repository.watchlist.toBlocking().first() ?? []
        XCTAssertEqual(list.map(\.symbol), ["AAPL", "NVDA"])

        repository.reorderWatchlist(symbols: ["NVDA", "AAPL"])
        let reorderExp = expectation(description: "Watchlist reordered")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { reorderExp.fulfill() }
        wait(for: [reorderExp], timeout: 1.0)

        list = try repository.watchlist.toBlocking().first() ?? []
        XCTAssertEqual(list.map(\.symbol), ["NVDA", "AAPL"])
    }

    func testLimitOrderAndPriceAlertCoreDataLifecycle() throws {
        let persistence = PersistenceController(inMemory: true)
        let repository = PortfolioRepository(persistenceController: persistence)

        let placed = try repository.placeLimitOrder(
            LimitOrderRequest(symbol: "AAPL", side: .buy, shares: Decimal(2), limitPrice: Decimal(180))
        ).toBlocking().single()
        XCTAssertEqual(placed.status, .pending)

        let filled = try repository.fillLimitOrder(id: placed.id, fillPrice: Decimal(175)).toBlocking().single()
        XCTAssertEqual(filled.price, Decimal(175))

        let account = try repository.account.toBlocking().first()
        XCTAssertEqual(account?.cash, Decimal(9_650))

        let alert = try repository.createPriceAlert(
            symbol: "AAPL",
            targetPrice: Decimal(200),
            direction: .above
        ).toBlocking().single()
        XCTAssertTrue(alert.isActive)

        repository.markPriceAlertTriggered(id: alert.id, triggeredAt: Date())
        let triggerWait = expectation(description: "Alert triggered saved")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { triggerWait.fulfill() }
        wait(for: [triggerWait], timeout: 1.0)

        let alerts = try repository.priceAlerts.toBlocking().first() ?? []
        XCTAssertEqual(alerts.first?.isActive, false)
    }

    // MARK: - Reset

    func testResetAccountUsesChosenBalanceClearsAccountDataAndKeepsWatchlistAndAlerts() throws {
        let persistence = PersistenceController(inMemory: true)
        let repository = PortfolioRepository(persistenceController: persistence)
        repository.seedInitialWatchlistIfNeeded(defaultSymbols: ["NVDA", "AAPL", "MSFT"])
        let watchlistBefore = try repository.watchlist.toBlocking().first() ?? []
        let createdBefore = try XCTUnwrap(repository.account.toBlocking().first()).createdAt

        try seedTradingActivity(in: repository)
        let alert = try repository.createPriceAlert(symbol: "AAPL", targetPrice: Decimal(250), direction: .above)
            .toBlocking().single()

        let summary = try repository.resetAccount(startingCash: Decimal(1_000)).toBlocking().single()
        XCTAssertEqual(summary.cash, Decimal(1_000))
        XCTAssertEqual(summary.startingCash, Decimal(1_000))
        XCTAssertGreaterThan(summary.createdAt, createdBefore)

        let account = try XCTUnwrap(repository.account.toBlocking().first())
        XCTAssertEqual(account, summary)
        XCTAssertEqual(try repository.positions.toBlocking().first(), [])
        XCTAssertEqual(try repository.orders.toBlocking().first(), [])
        XCTAssertEqual(try repository.limitOrders.toBlocking().first(), [])
        XCTAssertEqual(try repository.watchlist.toBlocking().first(), watchlistBefore, "Watchlist and its order are kept")
        XCTAssertEqual(watchlistBefore.map(\.symbol), ["NVDA", "AAPL", "MSFT"])
        XCTAssertEqual(try repository.priceAlerts.toBlocking().first(), [alert], "Price alerts are kept")

        let counts = storeCounts(persistence)
        XCTAssertEqual(counts.positions, 0)
        XCTAssertEqual(counts.orders, 0)
        XCTAssertEqual(counts.limitOrders, 0)
        XCTAssertEqual(counts.accounts, 1, "The single account is updated, not duplicated")
        XCTAssertEqual(counts.watchlist, 3)
        XCTAssertEqual(counts.alerts, 1)

        // The serial writer keeps working normally after a reset.
        _ = try repository.executeTrade(TradeRequest(symbol: "AAPL", side: .buy, shares: Decimal(2), price: Decimal(100)))
            .toBlocking().single()
        XCTAssertEqual(try repository.account.toBlocking().first()?.cash, Decimal(800))
        XCTAssertEqual(try repository.account.toBlocking().first()?.startingCash, Decimal(1_000))
    }

    func testResetAccountSurvivesRelaunch() throws {
        let persistence = PersistenceController(inMemory: true)
        let repository = PortfolioRepository(persistenceController: persistence)
        _ = try repository.resetAccount(startingCash: Decimal(500)).toBlocking().single()

        // A new repository on the same store must not reseed $10,000 over the reset account.
        let relaunched = PortfolioRepository(persistenceController: persistence)
        let account = try relaunched.account.toBlocking().first()
        XCTAssertEqual(account?.cash, Decimal(500))
        XCTAssertEqual(account?.startingCash, Decimal(500))
    }

    func testResetAccountRejectsNonPositiveAmountsWithoutChangingAnything() throws {
        let persistence = PersistenceController(inMemory: true)
        let repository = PortfolioRepository(persistenceController: persistence)
        try seedTradingActivity(in: repository)
        let accountBefore = try repository.account.toBlocking().first()

        for amount in [Decimal(0), Decimal(-500)] {
            XCTAssertThrowsError(try repository.resetAccount(startingCash: amount).toBlocking().single()) { error in
                XCTAssertEqual(error as? TradeError, .invalidStartingBalance)
            }
        }
        XCTAssertEqual(TradeError.invalidStartingBalance.errorDescription, "Choose a starting balance greater than zero.")
        XCTAssertEqual(try repository.account.toBlocking().first(), accountBefore)
        XCTAssertEqual(storeCounts(persistence).positions, 1)
    }

    func testResetAccountRollsBackEverythingWhenTheSaveFails() throws {
        let persistence = PersistenceController(inMemory: true)
        let saveFailure = SaveFailureSwitch()
        let repository = PortfolioRepository(persistenceController: persistence, saveWriter: saveFailure.save)
        try seedTradingActivity(in: repository)

        let accountBefore = try repository.account.toBlocking().first()
        let positionsBefore = try repository.positions.toBlocking().first()
        let ordersBefore = try repository.orders.toBlocking().first()
        let limitOrdersBefore = try repository.limitOrders.toBlocking().first()
        let countsBefore = storeCounts(persistence)

        saveFailure.isFailing = true
        XCTAssertThrowsError(try repository.resetAccount(startingCash: Decimal(1_000)).toBlocking().single()) { error in
            guard case TradeError.persistenceFailed = error else {
                return XCTFail("Expected persistenceFailed, got \(error)")
            }
        }

        XCTAssertEqual(try repository.account.toBlocking().first(), accountBefore)
        XCTAssertEqual(try repository.positions.toBlocking().first(), positionsBefore)
        XCTAssertEqual(try repository.orders.toBlocking().first(), ordersBefore)
        XCTAssertEqual(try repository.limitOrders.toBlocking().first(), limitOrdersBefore)
        XCTAssertEqual(storeCounts(persistence), countsBefore, "Nothing in the store was erased")

        // The rollback leaves the writer clean: the next write sees the untouched data, not
        // half-deleted objects, and a retried reset succeeds.
        saveFailure.isFailing = false
        let sell = try repository.executeTrade(TradeRequest(symbol: "AAPL", side: .sell, shares: Decimal(1), price: Decimal(100)))
            .toBlocking().single()
        XCTAssertEqual(sell.side, .sell)
        XCTAssertEqual(try repository.positions.toBlocking().first()?.first?.shares, Decimal(3))

        _ = try repository.resetAccount(startingCash: Decimal(1_000)).toBlocking().single()
        XCTAssertEqual(storeCounts(persistence).positions, 0)
        XCTAssertEqual(try repository.account.toBlocking().first()?.cash, Decimal(1_000))
    }

    func testLimitFillQueuedBeforeAResetIsWipedByIt() throws {
        let persistence = PersistenceController(inMemory: true)
        let repository = PortfolioRepository(persistenceController: persistence)
        let pending = try repository.placeLimitOrder(
            LimitOrderRequest(symbol: "AAPL", side: .buy, shares: Decimal(2), limitPrice: Decimal(180))
        ).toBlocking().single()

        // Subscribing enqueues the work on the serial writer, so the fill runs first.
        let fill = expectation(description: "fill finished")
        let reset = expectation(description: "reset finished")
        var fillResult: Result<OrderRecord, Error>?
        let bag = DisposeBag()
        repository.fillLimitOrder(id: pending.id, fillPrice: Decimal(175))
            .subscribe(onSuccess: { fillResult = .success($0); fill.fulfill() },
                       onFailure: { fillResult = .failure($0); fill.fulfill() })
            .disposed(by: bag)
        repository.resetAccount(startingCash: Decimal(500))
            .subscribe(onSuccess: { _ in reset.fulfill() }, onFailure: { XCTFail("\($0)") })
            .disposed(by: bag)
        wait(for: [fill, reset], timeout: 5, enforceOrder: true)

        if case .failure(let error) = fillResult { XCTFail("Fill should land before the reset: \(error)") }
        try assertFreshAccount(repository, persistence: persistence, cash: Decimal(500))
    }

    func testLimitFillQueuedAfterAResetFindsNoOrder() throws {
        let persistence = PersistenceController(inMemory: true)
        let repository = PortfolioRepository(persistenceController: persistence)
        let pending = try repository.placeLimitOrder(
            LimitOrderRequest(symbol: "AAPL", side: .buy, shares: Decimal(2), limitPrice: Decimal(180))
        ).toBlocking().single()

        let reset = expectation(description: "reset finished")
        let fill = expectation(description: "fill finished")
        var fillError: Error?
        let bag = DisposeBag()
        repository.resetAccount(startingCash: Decimal(500))
            .subscribe(onSuccess: { _ in reset.fulfill() }, onFailure: { XCTFail("\($0)") })
            .disposed(by: bag)
        // The matcher saw the order as pending a moment ago and fires anyway.
        repository.fillLimitOrder(id: pending.id, fillPrice: Decimal(175))
            .subscribe(onSuccess: { _ in XCTFail("Fill must not succeed after a reset"); fill.fulfill() },
                       onFailure: { fillError = $0; fill.fulfill() })
            .disposed(by: bag)
        wait(for: [reset, fill], timeout: 5)

        XCTAssertEqual(fillError as? TradeError, .orderNotFound, "The matcher already ignores orderNotFound")
        try assertFreshAccount(repository, persistence: persistence, cash: Decimal(500))
    }

    func testFillsRacingAResetFromOtherThreadsNeverLeaveStaleData() throws {
        // Fire fills and a reset from different queues at the same moment, many times over.
        // Whatever the interleaving, the end state must be the fresh account.
        for iteration in 0..<15 {
            let persistence = PersistenceController(inMemory: true)
            let repository = PortfolioRepository(persistenceController: persistence)
            var pendingIds: [UUID] = []
            for symbol in ["AAPL", "MSFT", "NVDA"] {
                pendingIds.append(try repository.placeLimitOrder(
                    LimitOrderRequest(symbol: symbol, side: .buy, shares: Decimal(1), limitPrice: Decimal(100))
                ).toBlocking().single().id)
            }

            let done = expectation(description: "all writes finished \(iteration)")
            done.expectedFulfillmentCount = pendingIds.count + 1
            let bag = DisposeBag()
            let start = DispatchGroup()
            start.enter()
            for id in pendingIds {
                DispatchQueue.global(qos: .userInitiated).async {
                    start.wait()
                    repository.fillLimitOrder(id: id, fillPrice: Decimal(99))
                        .subscribe(onSuccess: { _ in done.fulfill() }, onFailure: { error in
                            XCTAssertEqual(error as? TradeError, .orderNotFound)
                            done.fulfill()
                        })
                        .disposed(by: bag)
                }
            }
            DispatchQueue.global(qos: .userInitiated).async {
                start.wait()
                repository.resetAccount(startingCash: Decimal(1_000))
                    .subscribe(onSuccess: { _ in done.fulfill() }, onFailure: { XCTFail("\($0)"); done.fulfill() })
                    .disposed(by: bag)
            }
            start.leave()
            wait(for: [done], timeout: 5)

            try assertFreshAccount(repository, persistence: persistence, cash: Decimal(1_000))
        }
    }

    func testInMemoryRepositoryResetMatchesCoreDataSemantics() throws {
        let repository = InMemoryPortfolioRepository()
        repository.seedInitialWatchlistIfNeeded(defaultSymbols: ["AAPL", "MSFT"])

        let summary = try repository.resetAccount(startingCash: Decimal(100_000)).toBlocking().single()
        XCTAssertEqual(summary.cash, Decimal(100_000))
        XCTAssertEqual(summary.startingCash, Decimal(100_000))
        XCTAssertEqual(try repository.account.toBlocking().first(), summary)
        XCTAssertEqual(try repository.positions.toBlocking().first(), [])
        XCTAssertEqual(try repository.orders.toBlocking().first(), [])
        XCTAssertEqual(try repository.limitOrders.toBlocking().first(), [])
        XCTAssertEqual(try repository.watchlist.toBlocking().first()?.map(\.symbol), ["AAPL", "MSFT"])

        XCTAssertThrowsError(try repository.resetAccount(startingCash: .zero).toBlocking().single()) { error in
            XCTAssertEqual(error as? TradeError, .invalidStartingBalance)
        }
        XCTAssertEqual(try repository.account.toBlocking().first(), summary)
    }

    // MARK: - Helpers

    /// A buy that leaves a position, an order in history, and one pending limit order.
    private func seedTradingActivity(in repository: PortfolioRepository) throws {
        _ = try repository.executeTrade(TradeRequest(symbol: "AAPL", side: .buy, shares: Decimal(4), price: Decimal(100)))
            .toBlocking().single()
        _ = try repository.placeLimitOrder(
            LimitOrderRequest(symbol: "MSFT", side: .buy, shares: Decimal(1), limitPrice: Decimal(300))
        ).toBlocking().single()
    }

    private func assertFreshAccount(
        _ repository: PortfolioRepository,
        persistence: PersistenceController,
        cash: Decimal,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let account = try XCTUnwrap(repository.account.toBlocking().first(), file: file, line: line)
        XCTAssertEqual(account.cash, cash, "No stale cash change", file: file, line: line)
        XCTAssertEqual(account.startingCash, cash, file: file, line: line)
        XCTAssertEqual(try repository.positions.toBlocking().first(), [], "No stale position", file: file, line: line)
        XCTAssertEqual(try repository.orders.toBlocking().first(), [], "No stale order", file: file, line: line)
        XCTAssertEqual(try repository.limitOrders.toBlocking().first(), [], file: file, line: line)
        let counts = storeCounts(persistence)
        XCTAssertEqual(counts.positions + counts.orders + counts.limitOrders, 0, "Store has stale rows", file: file, line: line)
        XCTAssertEqual(counts.accounts, 1, file: file, line: line)
    }

    private struct StoreCounts: Equatable {
        let accounts: Int
        let positions: Int
        let orders: Int
        let limitOrders: Int
        let watchlist: Int
        let alerts: Int
    }

    /// Counts straight from the store (a fresh context), independent of the repository's relays.
    private func storeCounts(_ persistence: PersistenceController) -> StoreCounts {
        let context = persistence.newBackgroundContext()
        var counts: StoreCounts!
        context.performAndWait {
            func count(_ entity: String) -> Int {
                (try? context.count(for: NSFetchRequest<NSManagedObject>(entityName: entity))) ?? -1
            }
            counts = StoreCounts(
                accounts: count("Account"),
                positions: count("Position"),
                orders: count("Order"),
                limitOrders: count("LimitOrder"),
                watchlist: count("WatchlistItem"),
                alerts: count("PriceAlert")
            )
        }
        return counts
    }

    func testEveryLedgerEmissionIsConsistentAndOnePerWrite() throws {
        let repository = PortfolioRepository(persistenceController: PersistenceController(inMemory: true))
        let disposeBag = DisposeBag()
        var states: [PortfolioLedgerState] = []
        repository.ledger.subscribe(onNext: { states.append($0) }).disposed(by: disposeBag)

        for (side, shares) in [(TradeSide.buy, Decimal(10)), (.buy, Decimal(5)), (.sell, Decimal(4)), (.sell, Decimal(11))] {
            _ = try repository.executeTrade(TradeRequest(symbol: "AAPL", side: side, shares: shares, price: 100)).toBlocking().single()
        }
        _ = try repository.resetAccount(startingCash: 1_000).toBlocking().single()

        XCTAssertEqual(states.map { $0.orders.count }, [0, 1, 2, 3, 4, 0], "One emission per write")
        for (index, state) in states.enumerated() {
            // Positions always match a replay of the orders that came with them, and the cash
            // matches what those orders spent.
            let replayed = RealizedGainsCalculator.calculate(state.orders).heldPositions
            XCTAssertEqual(Dictionary(uniqueKeysWithValues: state.positions.map { ($0.symbol, $0) }), replayed, "State \(index)")
            let spent = state.orders.reduce(Decimal.zero) { sum, order in
                let total = PortfolioMath.estimatedOrderTotal(shares: order.shares, price: order.price)
                return order.side == .buy ? sum + total : sum - total
            }
            XCTAssertEqual(state.account.cash, state.account.startingCash - spent, "State \(index)")
        }
        XCTAssertEqual(states.last?.account.startingCash, 1_000)
    }

    func testPerFieldStreamsOnlyEmitWhenTheirFieldChanges() throws {
        let repository = PortfolioRepository(persistenceController: PersistenceController(inMemory: true))
        let disposeBag = DisposeBag()
        var alertEmissions = 0
        var positionEmissions = 0
        repository.priceAlerts.subscribe(onNext: { _ in alertEmissions += 1 }).disposed(by: disposeBag)
        repository.positions.subscribe(onNext: { _ in positionEmissions += 1 }).disposed(by: disposeBag)

        _ = try repository.executeTrade(TradeRequest(symbol: "AAPL", side: .buy, shares: 1, price: 100)).toBlocking().single()

        XCTAssertEqual(positionEmissions, 2, "Initial value, then the new position")
        XCTAssertEqual(alertEmissions, 1, "A trade doesn't re-send unchanged alerts")
    }

    // MARK: - Start prices

    func testCreatingTheAccountRecordsOneStartPricePerTickerInTheSameSave() throws {
        let persistence = PersistenceController(inMemory: true)
        let prices = StartPriceBox(["AAPL": 180, "MSFT": Decimal(string: "414.25")!, "NVDA": 130, "DEAD": 0])
        let repository = PortfolioRepository(persistenceController: persistence, startPriceProvider: prices.read)

        let expected: [String: Decimal] = ["AAPL": 180, "MSFT": Decimal(string: "414.25")!, "NVDA": 130]
        XCTAssertEqual(storedStartPrices(persistence), expected, "One row per ticker; a zero price isn't recorded")
        XCTAssertEqual(try repository.ledger.toBlocking().first()?.startPrices, expected)
        XCTAssertEqual(prices.reads, 1, "Read once, for the new account")

        // A relaunch on the same store finds the account and leaves its start prices alone.
        prices.set(["AAPL": 999])
        let relaunched = PortfolioRepository(persistenceController: persistence, startPriceProvider: prices.read)
        XCTAssertEqual(try relaunched.ledger.toBlocking().first()?.startPrices, expected)
        XCTAssertEqual(storedStartPrices(persistence), expected)
        XCTAssertEqual(prices.reads, 1)
    }

    func testResetReplacesStartPricesWithTodaysInTheSameSaveAsTheAccount() throws {
        let persistence = PersistenceController(inMemory: true)
        let prices = StartPriceBox(["AAPL": 100, "MSFT": 200, "NVDA": 50])
        let saves = SaveSpy()
        let repository = PortfolioRepository(
            persistenceController: persistence,
            startPriceProvider: prices.read,
            saveWriter: saves.save
        )
        try seedTradingActivity(in: repository)
        let before = try XCTUnwrap(repository.ledger.toBlocking().first())
        XCTAssertEqual(before.startPrices, ["AAPL": 100, "MSFT": 200, "NVDA": 50])

        var states: [PortfolioLedgerState] = []
        let disposeBag = DisposeBag()
        repository.ledger.subscribe(onNext: { states.append($0) }).disposed(by: disposeBag)

        // NVDA has no price today; TSLA is new.
        prices.set(["AAPL": 120, "MSFT": 180, "TSLA": 250])
        saves.reset()
        let summary = try repository.resetAccount(startingCash: 1_000).toBlocking().single()

        let after: [String: Decimal] = ["AAPL": 120, "MSFT": 180, "TSLA": 250]
        XCTAssertEqual(storedStartPrices(persistence), after, "Old rows are gone, new ones in place")
        XCTAssertEqual(try repository.ledger.toBlocking().first()?.startPrices, after)
        XCTAssertGreaterThan(summary.createdAt, before.account.createdAt)

        // One save carried the account change, the deleted rows and the new rows together.
        XCTAssertEqual(saves.records.count, 1)
        let save = try XCTUnwrap(saves.records.first)
        XCTAssertEqual(save.updated["Account"], 1)
        XCTAssertEqual(save.deleted["StartPrice"], 3)
        XCTAssertEqual(save.inserted["StartPrice"], 3)

        // Every value subscribers saw pairs an account with its own start prices.
        XCTAssertEqual(states.count, 2, "The current value, then the reset")
        for (index, state) in states.enumerated() {
            if state.account.createdAt == before.account.createdAt {
                XCTAssertEqual(state.startPrices, before.startPrices, "State \(index)")
                XCTAssertEqual(state.account.startingCash, 10_000, "State \(index)")
            } else {
                XCTAssertEqual(state.startPrices, after, "State \(index)")
                XCTAssertEqual(state.account, summary, "State \(index)")
            }
        }
    }

    func testFailedResetKeepsTheOldStartPrices() throws {
        let persistence = PersistenceController(inMemory: true)
        let prices = StartPriceBox(["AAPL": 100])
        let saveFailure = SaveFailureSwitch()
        let repository = PortfolioRepository(
            persistenceController: persistence,
            startPriceProvider: prices.read,
            saveWriter: saveFailure.save
        )
        prices.set(["AAPL": 300])
        saveFailure.isFailing = true
        XCTAssertThrowsError(try repository.resetAccount(startingCash: 1_000).toBlocking().single())

        XCTAssertEqual(storedStartPrices(persistence), ["AAPL": 100])
        XCTAssertEqual(try repository.ledger.toBlocking().first()?.startPrices, ["AAPL": 100])
    }

    func testInMemoryRepositoryRecordsAndReplacesStartPricesLikeCoreData() throws {
        let prices = StartPriceBox(["AAPL": 100, "DEAD": 0])
        let repository = InMemoryPortfolioRepository(startPriceProvider: prices.read)
        XCTAssertEqual(try repository.ledger.toBlocking().first()?.startPrices, ["AAPL": 100])

        prices.set(["AAPL": 120, "MSFT": 180])
        _ = try repository.resetAccount(startingCash: 1_000).toBlocking().single()
        XCTAssertEqual(try repository.ledger.toBlocking().first()?.startPrices, ["AAPL": 120, "MSFT": 180])
    }

    /// Start prices straight from the store.
    private func storedStartPrices(_ persistence: PersistenceController) -> [String: Decimal] {
        let context = persistence.newBackgroundContext()
        var prices: [String: Decimal] = [:]
        context.performAndWait {
            for entity in (try? context.fetch(NSFetchRequest<StartPriceEntity>(entityName: "StartPrice"))) ?? [] {
                XCTAssertNil(prices[entity.symbol], "Duplicate row for \(entity.symbol)")
                prices[entity.symbol] = entity.price.decimalValue
            }
        }
        return prices
    }
}

/// Test-only save hook: saves normally until `isFailing` is set, then throws without saving.
private final class SaveFailureSwitch {
    private let lock = NSLock()
    private var failing = false

    var isFailing: Bool {
        get { lock.lock(); defer { lock.unlock() }; return failing }
        set { lock.lock(); failing = newValue; lock.unlock() }
    }

    struct InjectedFailure: Error {}

    func save(_ context: NSManagedObjectContext) throws {
        if isFailing { throw InjectedFailure() }
        try context.save()
    }
}

/// Prices the repository reads as start prices; tests change them between account events.
private final class StartPriceBox {
    private let lock = NSLock()
    private var prices: [String: Decimal]
    private var readCount = 0

    init(_ prices: [String: Decimal]) { self.prices = prices }

    var reads: Int { lock.lock(); defer { lock.unlock() }; return readCount }

    func set(_ newPrices: [String: Decimal]) { lock.lock(); prices = newPrices; lock.unlock() }

    func read() -> [String: Decimal] {
        lock.lock(); defer { lock.unlock() }
        readCount += 1
        return prices
    }
}

/// Saves normally and records, per save, how many objects of each entity it inserted, updated
/// and deleted.
private final class SaveSpy {
    struct Record {
        let inserted: [String: Int]
        let updated: [String: Int]
        let deleted: [String: Int]
    }

    private let lock = NSLock()
    private var saved: [Record] = []

    var records: [Record] { lock.lock(); defer { lock.unlock() }; return saved }

    func reset() { lock.lock(); saved = []; lock.unlock() }

    func save(_ context: NSManagedObjectContext) throws {
        func counts(_ objects: Set<NSManagedObject>) -> [String: Int] {
            objects.reduce(into: [:]) { $0[$1.entity.name ?? "?", default: 0] += 1 }
        }
        let record = Record(
            inserted: counts(context.insertedObjects),
            updated: counts(context.updatedObjects),
            deleted: counts(context.deletedObjects)
        )
        try context.save()
        lock.lock(); saved.append(record); lock.unlock()
    }
}
