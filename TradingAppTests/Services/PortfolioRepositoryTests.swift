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
}
