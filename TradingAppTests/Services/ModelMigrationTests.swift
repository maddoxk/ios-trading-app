import CoreData
import XCTest
import RxBlocking
@testable import TradingApp

/// A store written by an earlier version of the app must open under the current model with every
/// row intact, through the same options `PersistenceController` uses in the app.
final class ModelMigrationTests: XCTestCase {

    private var storeDirectory: URL!

    override func setUpWithError() throws {
        storeDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("ModelMigrationTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: storeDirectory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: storeDirectory)
    }

    private var compiledModelURL: URL {
        get throws {
            try XCTUnwrap(Bundle(for: PersistenceController.self).url(forResource: "Model", withExtension: "momd"))
        }
    }

    /// The model the app shipped with before start prices.
    private func originalModel() throws -> NSManagedObjectModel {
        try XCTUnwrap(NSManagedObjectModel(contentsOf: try compiledModelURL.appendingPathComponent("Model.mom")))
    }

    func testModelV2IsTheCurrentVersionAndOnlyAddsStartPrice() throws {
        // Guards the generator's sort-order pitfall: the compiled bundle must name ModelV2 as current.
        let info = try XCTUnwrap(NSDictionary(contentsOf: try compiledModelURL.appendingPathComponent("VersionInfo.plist")))
        XCTAssertEqual(info["NSManagedObjectModel_CurrentVersionName"] as? String, "ModelV2")

        let current = try XCTUnwrap(NSManagedObjectModel(contentsOf: try compiledModelURL))
        let original = try originalModel()
        XCTAssertEqual(
            Set(current.entitiesByName.keys).subtracting(original.entitiesByName.keys),
            ["StartPrice"]
        )
        for (name, entity) in original.entitiesByName {
            XCTAssertEqual(current.entitiesByName[name]?.versionHash, entity.versionHash, "\(name) is unchanged")
        }
        let mapping = try NSMappingModel.inferredMappingModel(forSourceModel: original, destinationModel: current)
        XCTAssertNotNil(mapping, "Lightweight migration can infer the mapping")
    }

    func testAStoreFromTheOriginalModelMigratesWithEveryRowAndShowsTheEmptyComparison() throws {
        let url = storeDirectory.appendingPathComponent("Model.sqlite")
        let createdAt = Date(timeIntervalSince1970: 1_690_000_000)
        let orderIds = (UUID(), UUID())
        let limitId = UUID()
        let alertId = UUID()

        // 1. Write a store with the original model: an account, a position, two orders (a buy
        //    and a partial sell) linked to it, a pending limit order, an alert and the watchlist.
        let original = try originalModel()
        let coordinator = NSPersistentStoreCoordinator(managedObjectModel: original)
        let oldStore = try coordinator.addPersistentStore(ofType: NSSQLiteStoreType, configurationName: nil, at: url)
        let writer = NSManagedObjectContext(concurrencyType: .privateQueueConcurrencyType)
        writer.persistentStoreCoordinator = coordinator
        var saveError: Error?
        writer.performAndWait {
            func insert(_ entity: String, _ values: [String: Any]) -> NSManagedObject {
                let object = NSManagedObject(entity: original.entitiesByName[entity]!, insertInto: writer)
                object.setValuesForKeys(values)
                return object
            }
            _ = insert("Account", ["cash": NSDecimalNumber(string: "8170.50"), "startingCash": NSDecimalNumber(string: "10000"), "createdAt": createdAt])
            let position = insert("Position", ["symbol": "AAPL", "shares": NSDecimalNumber(string: "7.5"), "avgCost": NSDecimalNumber(string: "182.10")])
            let buy = insert("Order", [
                "id": orderIds.0, "symbol": "AAPL", "side": "buy", "shares": NSDecimalNumber(string: "10"),
                "price": NSDecimalNumber(string: "182.10"), "filledAt": createdAt.addingTimeInterval(60)
            ])
            let sell = insert("Order", [
                "id": orderIds.1, "symbol": "AAPL", "side": "sell", "shares": NSDecimalNumber(string: "2.5"),
                "price": NSDecimalNumber(string: "190"), "filledAt": createdAt.addingTimeInterval(120)
            ])
            buy.setValue(position, forKey: "position")
            sell.setValue(position, forKey: "position")
            _ = insert("LimitOrder", [
                "id": limitId, "symbol": "MSFT", "side": "buy", "shares": NSDecimalNumber(string: "1"),
                "limitPrice": NSDecimalNumber(string: "300"), "status": "pending", "createdAt": createdAt
            ])
            _ = insert("PriceAlert", [
                "id": alertId, "symbol": "NVDA", "targetPrice": NSDecimalNumber(string: "150"),
                "direction": "above", "isActive": true, "createdAt": createdAt
            ])
            for (index, symbol) in ["NVDA", "AAPL"].enumerated() {
                _ = insert("WatchlistItem", ["symbol": symbol, "sortIndex": Int16(index), "addedAt": createdAt])
            }
            do { try writer.save() } catch { saveError = error }
        }
        XCTAssertNil(saveError)
        try coordinator.remove(oldStore)

        let current = try XCTUnwrap(NSManagedObjectModel(contentsOf: try compiledModelURL))
        let oldMetadata = try NSPersistentStoreCoordinator.metadataForPersistentStore(ofType: NSSQLiteStoreType, at: url)
        XCTAssertFalse(current.isConfiguration(withName: nil, compatibleWithStoreMetadata: oldMetadata), "The store really needs migrating")

        // 2. Open it the way the app does. Start prices are offered, but an existing account must
        //    not pick them up: they'd be today's prices, not the ones it started with.
        let persistence = PersistenceController(storeURL: url)
        XCTAssertEqual(persistence.container.persistentStoreCoordinator.persistentStores.count, 1, "The store loaded")
        let newMetadata = try NSPersistentStoreCoordinator.metadataForPersistentStore(ofType: NSSQLiteStoreType, at: url)
        XCTAssertTrue(current.isConfiguration(withName: nil, compatibleWithStoreMetadata: newMetadata), "Migrated in place")

        let repository = PortfolioRepository(persistenceController: persistence, startPriceProvider: { ["AAPL": 200, "MSFT": 400] })
        let ledger = try XCTUnwrap(repository.ledger.toBlocking().first())
        XCTAssertEqual(ledger.account, AccountSummary(cash: Decimal(string: "8170.50")!, startingCash: 10_000, createdAt: createdAt))
        XCTAssertEqual(ledger.positions, [PositionRecord(symbol: "AAPL", shares: Decimal(string: "7.5")!, avgCost: Decimal(string: "182.10")!)])
        XCTAssertEqual(ledger.orders.map(\.id), [orderIds.1, orderIds.0], "Both orders, newest first")
        XCTAssertEqual(ledger.orders.map(\.side), [.sell, .buy])
        XCTAssertEqual(ledger.orders.first?.shares, Decimal(string: "2.5"))
        XCTAssertEqual(ledger.limitOrders.map(\.id), [limitId])
        XCTAssertEqual(ledger.limitOrders.first?.status, .pending)
        XCTAssertEqual(ledger.priceAlerts.map(\.id), [alertId])
        XCTAssertEqual(try repository.watchlist.toBlocking().first()?.map(\.symbol), ["NVDA", "AAPL"])
        XCTAssertEqual(ledger.startPrices, [:], "No start prices were recorded for this account")

        let context = persistence.newBackgroundContext()
        context.performAndWait {
            let orders = (try? context.fetch(NSFetchRequest<OrderEntity>(entityName: "Order"))) ?? []
            XCTAssertEqual(orders.count, 2)
            XCTAssertTrue(orders.allSatisfy { $0.position?.symbol == "AAPL" }, "Order-to-position links survive")
            XCTAssertEqual((try? context.count(for: NSFetchRequest<NSManagedObject>(entityName: "StartPrice"))), 0)
        }

        // 3. The Portfolio card shows the honest empty state, not a reference built from today.
        let interactor = PortfolioInteractor(marketSimulator: FakeMarketSimulator(), repository: repository)
        let snapshot = try XCTUnwrap(interactor.portfolioSnapshot.toBlocking().first())
        let card = PortfolioPresenter.equalWeightViewModel(for: snapshot)
        XCTAssertNil(card.values)
        XCTAssertEqual(card.message, EqualWeightCopy.noStartPrices)

        // 4. The next practice account records its start prices.
        _ = try repository.resetAccount(startingCash: 1_000).toBlocking().single()
        XCTAssertEqual(try repository.ledger.toBlocking().first()?.startPrices, ["AAPL": 200, "MSFT": 400])
    }
}
