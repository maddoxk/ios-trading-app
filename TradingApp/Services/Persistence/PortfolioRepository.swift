import CoreData
import Foundation
import os
import RxRelay
import RxSwift

/// Core Data-backed implementation of `PortfolioRepositoryProtocol`.
/// Reads on `viewContext` and executes writes atomically on one serial writer context.
///
/// Creating or resetting the account records each ticker's start price (`startPriceProvider`)
/// in the same save, so an account never exists without the prices it started with. Accounts
/// from before the store had start prices keep none until their next reset.
///
/// Every write that touches the account (trades, limit orders, fills and resets) runs on one
/// serial writer context. Its private queue runs `perform` blocks one at a time, in the order
/// they were enqueued, so a limit order fill can never interleave with a reset: it either lands
/// before the reset (and is wiped by it) or after it (and finds no pending order).
final class PortfolioRepository: PortfolioRepositoryProtocol {

    /// Saves a context. Injectable only so tests can force a save failure; production uses `save()`.
    typealias SaveHandler = (NSManagedObjectContext) throws -> Void
    /// Each ticker's current price, read when an account is created or reset. Called on the
    /// writer's queue, so it must be safe to call off the main thread.
    typealias StartPriceProvider = () -> [String: Decimal]

    private let persistence: PersistenceController
    private let startingCash: Decimal
    /// Serial context for all account-mutating writes (see the type comment).
    private let writer: NSManagedObjectContext
    private let saveWriter: SaveHandler
    private let startPriceProvider: StartPriceProvider

    private let watchlistRelay = BehaviorRelay<[WatchlistEntry]>(value: [])
    /// The whole ledger, accepted once per reload (see `PortfolioLedgerState`).
    private let ledgerRelay: BehaviorRelay<PortfolioLedgerState>

    var watchlist: Observable<[WatchlistEntry]> { watchlistRelay.asObservable() }
    var ledger: Observable<PortfolioLedgerState> { ledgerRelay.asObservable() }
    // Per-field views of the same relay. Each emits only when its own field changes.
    var positions: Observable<[PositionRecord]> { ledgerRelay.map(\.positions).distinctUntilChanged() }
    var orders: Observable<[OrderRecord]> { ledgerRelay.map(\.orders).distinctUntilChanged() }
    var limitOrders: Observable<[LimitOrderRecord]> { ledgerRelay.map(\.limitOrders).distinctUntilChanged() }
    var priceAlerts: Observable<[PriceAlertRecord]> { ledgerRelay.map(\.priceAlerts).distinctUntilChanged() }
    var account: Observable<AccountSummary> { ledgerRelay.map(\.account).distinctUntilChanged() }

    init(
        persistenceController: PersistenceController,
        startingCash: Decimal = Decimal(10_000),
        startPriceProvider: @escaping StartPriceProvider = { [:] },
        saveWriter: @escaping SaveHandler = { try $0.save() }
    ) {
        self.persistence = persistenceController
        self.startingCash = startingCash
        self.writer = persistenceController.newBackgroundContext()
        self.writer.name = "PortfolioRepository.writer"
        self.saveWriter = saveWriter
        self.startPriceProvider = startPriceProvider
        self.ledgerRelay = BehaviorRelay(value: PortfolioLedgerState(
            account: AccountSummary(cash: startingCash, startingCash: startingCash, createdAt: Date()),
            positions: [], orders: [], limitOrders: [], priceAlerts: [], startPrices: [:]
        ))

        seedAccountIfNeededSync()
        reloadAllFromViewContext()
    }

    func seedInitialWatchlistIfNeeded(defaultSymbols: [String]) {
        let existingCount = fetchWatchlistCountSync()
        guard existingCount == 0 else { return }

        let bg = persistence.newBackgroundContext()
        bg.performAndWait {
            let now = Date()
            for (index, symbol) in defaultSymbols.enumerated() {
                let item = NSEntityDescription.insertNewObject(
                    forEntityName: "WatchlistItem",
                    into: bg
                ) as! WatchlistItemEntity
                item.symbol = symbol
                item.sortIndex = Int16(index)
                item.addedAt = now
            }
            guard bg.hasChanges else { return }
            do {
                try bg.save()
            } catch let error as NSError {
                Logger.persistence.error(
                    "Watchlist seed failed: \(error.domain, privacy: .private) \(error.code, privacy: .private)"
                )
            }
        }
        reloadAllFromViewContext()
    }

    func addToWatchlist(symbol: String) {
        let bg = persistence.newBackgroundContext()
        bg.perform { [weak self] in
            guard let self else { return }
            let fetch = NSFetchRequest<WatchlistItemEntity>(entityName: "WatchlistItem")
            fetch.predicate = NSPredicate(format: "symbol == %@", symbol)
            if let existing = try? bg.fetch(fetch), !existing.isEmpty {
                return
            }

            let allFetch = NSFetchRequest<WatchlistItemEntity>(entityName: "WatchlistItem")
            let current = (try? bg.fetch(allFetch)) ?? []
            let nextIndex = (current.map(\.sortIndex).max() ?? -1) + 1

            let item = NSEntityDescription.insertNewObject(
                forEntityName: "WatchlistItem",
                into: bg
            ) as! WatchlistItemEntity
            item.symbol = symbol
            item.sortIndex = nextIndex
            item.addedAt = Date()

            do {
                try bg.save()
                self.reloadOnMain()
            } catch {
                bg.rollback()
            }
        }
    }

    func removeFromWatchlist(symbol: String) {
        let bg = persistence.newBackgroundContext()
        bg.perform { [weak self] in
            guard let self else { return }
            let fetch = NSFetchRequest<WatchlistItemEntity>(entityName: "WatchlistItem")
            fetch.predicate = NSPredicate(format: "symbol == %@", symbol)
            guard let matches = try? bg.fetch(fetch), !matches.isEmpty else { return }
            matches.forEach { bg.delete($0) }

            do {
                try bg.save()
                self.reloadOnMain()
            } catch {
                bg.rollback()
            }
        }
    }

    func reorderWatchlist(symbols: [String]) {
        let bg = persistence.newBackgroundContext()
        bg.perform { [weak self] in
            guard let self else { return }
            let fetch = NSFetchRequest<WatchlistItemEntity>(entityName: "WatchlistItem")
            let items = (try? bg.fetch(fetch)) ?? []
            let indexMap = Dictionary(uniqueKeysWithValues: symbols.enumerated().map { ($1, Int16($0)) })
            var fallbackIndex = Int16(symbols.count)
            for item in items {
                if let newIndex = indexMap[item.symbol] {
                    item.sortIndex = newIndex
                } else {
                    item.sortIndex = fallbackIndex
                    fallbackIndex += 1
                }
            }
            do {
                if bg.hasChanges {
                    try bg.save()
                }
                self.reloadOnMain()
            } catch {
                bg.rollback()
            }
        }
    }

    func executeTrade(_ request: TradeRequest) -> Single<OrderRecord> {
        Single.create { [weak self] single in
            guard let self else {
                single(.failure(TradeError.persistenceFailed("Repository deallocated")))
                return Disposables.create()
            }

            let bg = self.writer
            bg.perform {
                do {
                    let record = try self.applyTrade(request, in: bg)
                    try self.saveWriter(bg)
                    self.reloadOnMain {
                        single(.success(record))
                    }
                } catch let tradeError as TradeError {
                    bg.rollback()
                    single(.failure(tradeError))
                } catch {
                    bg.rollback()
                    single(.failure(TradeError.persistenceFailed(error.localizedDescription)))
                }
            }
            return Disposables.create()
        }
    }

    func placeLimitOrder(_ request: LimitOrderRequest) -> Single<LimitOrderRecord> {
        Single.create { [weak self] single in
            guard let self else {
                single(.failure(TradeError.persistenceFailed("Repository deallocated")))
                return Disposables.create()
            }

            let bg = self.writer
            bg.perform {
                do {
                    let accountEntity = try self.fetchOrCreateAccount(in: bg)
                    let positionFetch = NSFetchRequest<PositionEntity>(entityName: "Position")
                    positionFetch.predicate = NSPredicate(format: "symbol == %@", request.symbol)
                    let existingPosition = try bg.fetch(positionFetch).first

                    let validationRequest = TradeRequest(
                        symbol: request.symbol,
                        side: request.side,
                        shares: request.shares,
                        price: request.limitPrice
                    )
                    if let error = PortfolioMath.validateTrade(
                        request: validationRequest,
                        availableCash: accountEntity.cash.decimalValue,
                        ownedShares: existingPosition?.shares.decimalValue ?? .zero
                    ) {
                        bg.rollback()
                        single(.failure(error))
                        return
                    }

                    let entity = NSEntityDescription.insertNewObject(
                        forEntityName: "LimitOrder",
                        into: bg
                    ) as! LimitOrderEntity
                    entity.id = UUID()
                    entity.symbol = request.symbol
                    entity.side = request.side.rawValue
                    entity.shares = NSDecimalNumber(decimal: request.shares)
                    entity.limitPrice = NSDecimalNumber(decimal: request.limitPrice.rounded(scale: 2))
                    entity.status = LimitOrderStatus.pending.rawValue
                    entity.createdAt = Date()
                    entity.filledAt = nil

                    let record = entity.toRecord()
                    try self.saveWriter(bg)
                    self.reloadOnMain {
                        single(.success(record))
                    }
                } catch {
                    bg.rollback()
                    single(.failure(TradeError.persistenceFailed(error.localizedDescription)))
                }
            }
            return Disposables.create()
        }
    }

    func cancelLimitOrder(id: UUID) -> Single<Void> {
        Single.create { [weak self] single in
            guard let self else {
                single(.failure(TradeError.persistenceFailed("Repository deallocated")))
                return Disposables.create()
            }

            let bg = self.writer
            bg.perform {
                let fetch = NSFetchRequest<LimitOrderEntity>(entityName: "LimitOrder")
                fetch.predicate = NSPredicate(format: "id == %@", id as CVarArg)
                guard let entity = try? bg.fetch(fetch).first else {
                    single(.failure(TradeError.orderNotFound))
                    return
                }
                entity.status = LimitOrderStatus.cancelled.rawValue
                do {
                    try self.saveWriter(bg)
                    self.reloadOnMain {
                        single(.success(()))
                    }
                } catch {
                    bg.rollback()
                    single(.failure(TradeError.persistenceFailed(error.localizedDescription)))
                }
            }
            return Disposables.create()
        }
    }

    func fillLimitOrder(id: UUID, fillPrice: Decimal) -> Single<OrderRecord> {
        Single.create { [weak self] single in
            guard let self else {
                single(.failure(TradeError.persistenceFailed("Repository deallocated")))
                return Disposables.create()
            }

            let bg = self.writer
            bg.perform {
                do {
                    let fetch = NSFetchRequest<LimitOrderEntity>(entityName: "LimitOrder")
                    fetch.predicate = NSPredicate(format: "id == %@ AND status == %@", id as CVarArg, LimitOrderStatus.pending.rawValue)
                    guard let limitEntity = try bg.fetch(fetch).first else {
                        single(.failure(TradeError.orderNotFound))
                        return
                    }

                    let tradeRequest = TradeRequest(
                        symbol: limitEntity.symbol,
                        side: TradeSide(rawValue: limitEntity.side) ?? .buy,
                        shares: limitEntity.shares.decimalValue,
                        price: fillPrice
                    )
                    let orderRecord = try self.applyTrade(tradeRequest, in: bg)
                    limitEntity.status = LimitOrderStatus.filled.rawValue
                    limitEntity.filledAt = orderRecord.filledAt

                    try self.saveWriter(bg)
                    self.reloadOnMain {
                        single(.success(orderRecord))
                    }
                } catch let tradeError as TradeError {
                    bg.rollback()
                    single(.failure(tradeError))
                } catch {
                    bg.rollback()
                    single(.failure(TradeError.persistenceFailed(error.localizedDescription)))
                }
            }
            return Disposables.create()
        }
    }

    func resetAccount(startingCash: Decimal) -> Single<AccountSummary> {
        Single.create { [weak self] single in
            guard let self else {
                single(.failure(TradeError.persistenceFailed("Repository deallocated")))
                return Disposables.create()
            }
            guard startingCash > .zero else {
                single(.failure(TradeError.invalidStartingBalance))
                return Disposables.create()
            }

            let bg = self.writer
            bg.perform {
                do {
                    // Object deletes (not NSBatchDeleteRequest) so the change merges into
                    // viewContext like any other save. Watchlist items and price alerts are kept.
                    for entityName in Self.accountScopedEntityNames {
                        let fetch = NSFetchRequest<NSManagedObject>(entityName: entityName)
                        fetch.includesPropertyValues = false
                        try bg.fetch(fetch).forEach(bg.delete)
                    }

                    let account = try self.fetchAccount(in: bg) ?? self.insertAccount(in: bg)
                    let amount = NSDecimalNumber(decimal: startingCash.rounded(scale: 2))
                    account.cash = amount
                    account.startingCash = amount
                    account.createdAt = Date()
                    // Today's prices replace the old ones in this same save.
                    self.insertStartPrices(in: bg)
                    let summary = account.toRecord()

                    try self.saveWriter(bg)
                    self.reloadOnMain {
                        single(.success(summary))
                    }
                } catch {
                    bg.rollback()
                    single(.failure(TradeError.persistenceFailed(error.localizedDescription)))
                }
            }
            return Disposables.create()
        }
    }

    /// Entities a reset erases. `Account` is updated in place; watchlist and alerts are kept.
    private static let accountScopedEntityNames = ["Order", "Position", "LimitOrder", "StartPrice"]

    func createPriceAlert(symbol: String, targetPrice: Decimal, direction: AlertDirection) -> Single<PriceAlertRecord> {
        Single.create { [weak self] single in
            guard let self else {
                single(.failure(TradeError.persistenceFailed("Repository deallocated")))
                return Disposables.create()
            }
            guard targetPrice > .zero else {
                single(.failure(TradeError.invalidPrice))
                return Disposables.create()
            }

            let bg = self.persistence.newBackgroundContext()
            bg.perform {
                let entity = NSEntityDescription.insertNewObject(
                    forEntityName: "PriceAlert",
                    into: bg
                ) as! PriceAlertEntity
                entity.id = UUID()
                entity.symbol = symbol
                entity.targetPrice = NSDecimalNumber(decimal: targetPrice.rounded(scale: 2))
                entity.direction = direction.rawValue
                entity.isActive = true
                entity.createdAt = Date()
                entity.triggeredAt = nil

                let record = entity.toRecord()
                do {
                    try bg.save()
                    self.reloadOnMain {
                        single(.success(record))
                    }
                } catch {
                    bg.rollback()
                    single(.failure(TradeError.persistenceFailed(error.localizedDescription)))
                }
            }
            return Disposables.create()
        }
    }

    func deletePriceAlert(id: UUID) {
        let bg = persistence.newBackgroundContext()
        bg.perform { [weak self] in
            guard let self else { return }
            let fetch = NSFetchRequest<PriceAlertEntity>(entityName: "PriceAlert")
            fetch.predicate = NSPredicate(format: "id == %@", id as CVarArg)
            guard let matches = try? bg.fetch(fetch), !matches.isEmpty else { return }
            matches.forEach { bg.delete($0) }
            do {
                try bg.save()
                self.reloadOnMain()
            } catch {
                bg.rollback()
            }
        }
    }

    func markPriceAlertTriggered(id: UUID, triggeredAt: Date) {
        let bg = persistence.newBackgroundContext()
        bg.perform { [weak self] in
            guard let self else { return }
            let fetch = NSFetchRequest<PriceAlertEntity>(entityName: "PriceAlert")
            fetch.predicate = NSPredicate(format: "id == %@ AND isActive == YES", id as CVarArg)
            guard let entity = try? bg.fetch(fetch).first else { return }
            entity.isActive = false
            entity.triggeredAt = triggeredAt
            do {
                try bg.save()
                self.reloadOnMain()
            } catch {
                bg.rollback()
            }
        }
    }

    // MARK: - Private Helpers

    private func applyTrade(_ request: TradeRequest, in bg: NSManagedObjectContext) throws -> OrderRecord {
        let accountEntity = try fetchOrCreateAccount(in: bg)
        let positionFetch = NSFetchRequest<PositionEntity>(entityName: "Position")
        positionFetch.predicate = NSPredicate(format: "symbol == %@", request.symbol)
        let existingPosition = try bg.fetch(positionFetch).first

        let availableCash = accountEntity.cash.decimalValue
        let ownedShares = existingPosition?.shares.decimalValue ?? .zero

        if let validationError = PortfolioMath.validateTrade(
            request: request,
            availableCash: availableCash,
            ownedShares: ownedShares
        ) {
            throw validationError
        }

        let totalAmount = PortfolioMath.estimatedOrderTotal(
            shares: request.shares,
            price: request.price
        )
        let now = Date()

        let orderEntity = NSEntityDescription.insertNewObject(
            forEntityName: "Order",
            into: bg
        ) as! OrderEntity
        orderEntity.id = UUID()
        orderEntity.symbol = request.symbol
        orderEntity.side = request.side.rawValue
        orderEntity.shares = NSDecimalNumber(decimal: request.shares)
        orderEntity.price = NSDecimalNumber(decimal: request.price)
        orderEntity.filledAt = now

        switch request.side {
        case .buy:
            let position: PositionEntity
            if let existingPosition {
                let newAvg = PortfolioMath.weightedAverageCost(
                    existingShares: existingPosition.shares.decimalValue,
                    existingAvgCost: existingPosition.avgCost.decimalValue,
                    addedShares: request.shares,
                    fillPrice: request.price
                )
                existingPosition.shares = NSDecimalNumber(
                    decimal: existingPosition.shares.decimalValue + request.shares
                )
                existingPosition.avgCost = NSDecimalNumber(decimal: newAvg)
                position = existingPosition
            } else {
                let newPos = NSEntityDescription.insertNewObject(
                    forEntityName: "Position",
                    into: bg
                ) as! PositionEntity
                newPos.symbol = request.symbol
                newPos.shares = NSDecimalNumber(decimal: request.shares)
                newPos.avgCost = NSDecimalNumber(decimal: request.price.rounded(scale: 4))
                position = newPos
            }
            orderEntity.position = position
            accountEntity.cash = NSDecimalNumber(decimal: (availableCash - totalAmount).rounded(scale: 2))

        case .sell:
            if let existingPosition {
                let remaining = existingPosition.shares.decimalValue - request.shares
                if remaining <= .zero {
                    orderEntity.position = nil
                    bg.delete(existingPosition)
                } else {
                    existingPosition.shares = NSDecimalNumber(decimal: remaining)
                    orderEntity.position = existingPosition
                }
            }
            accountEntity.cash = NSDecimalNumber(decimal: (availableCash + totalAmount).rounded(scale: 2))
        }

        return orderEntity.toRecord()
    }

    private func seedAccountIfNeededSync() {
        let bg = persistence.newBackgroundContext()
        bg.performAndWait {
            _ = try? fetchOrCreateAccount(in: bg)
            if bg.hasChanges {
                try? bg.save()
            }
        }
    }

    /// The account, created with its start prices if there isn't one yet. Both are inserted
    /// into `context`, so the caller's save writes them together.
    private func fetchOrCreateAccount(in context: NSManagedObjectContext) throws -> AccountEntity {
        if let existing = try fetchAccount(in: context) {
            return existing
        }
        let account = insertAccount(in: context)
        account.cash = NSDecimalNumber(decimal: startingCash)
        account.startingCash = NSDecimalNumber(decimal: startingCash)
        account.createdAt = Date()
        insertStartPrices(in: context)
        return account
    }

    private func fetchAccount(in context: NSManagedObjectContext) throws -> AccountEntity? {
        try context.fetch(NSFetchRequest<AccountEntity>(entityName: "Account")).first
    }

    private func insertAccount(in context: NSManagedObjectContext) -> AccountEntity {
        NSEntityDescription.insertNewObject(forEntityName: "Account", into: context) as! AccountEntity
    }

    /// One row per ticker with a price above zero. Callers delete any old rows first.
    private func insertStartPrices(in context: NSManagedObjectContext) {
        for (symbol, price) in startPriceProvider() where price > .zero {
            let entity = NSEntityDescription.insertNewObject(forEntityName: "StartPrice", into: context) as! StartPriceEntity
            entity.symbol = symbol
            entity.price = NSDecimalNumber(decimal: price)
        }
    }

    private func fetchWatchlistCountSync() -> Int {
        var count = 0
        let ctx = persistence.viewContext
        ctx.performAndWait {
            let fetch = NSFetchRequest<WatchlistItemEntity>(entityName: "WatchlistItem")
            count = (try? ctx.count(for: fetch)) ?? 0
        }
        return count
    }

    private func reloadOnMain(completion: (() -> Void)? = nil) {
        DispatchQueue.main.async { [weak self] in
            self?.reloadAllFromViewContext()
            completion?()
        }
    }

    private func reloadAllFromViewContext() {
        let ctx = persistence.viewContext
        ctx.performAndWait {
            let watchFetch = NSFetchRequest<WatchlistItemEntity>(entityName: "WatchlistItem")
            watchFetch.sortDescriptors = [NSSortDescriptor(key: "sortIndex", ascending: true)]
            let watchItems = ((try? ctx.fetch(watchFetch)) ?? []).map { $0.toRecord() }

            let posFetch = NSFetchRequest<PositionEntity>(entityName: "Position")
            posFetch.sortDescriptors = [NSSortDescriptor(key: "symbol", ascending: true)]
            let posItems = ((try? ctx.fetch(posFetch)) ?? []).map { $0.toRecord() }

            let orderFetch = NSFetchRequest<OrderEntity>(entityName: "Order")
            orderFetch.sortDescriptors = [NSSortDescriptor(key: "filledAt", ascending: false)]
            let orderItems = ((try? ctx.fetch(orderFetch)) ?? []).map { $0.toRecord() }

            let limitFetch = NSFetchRequest<LimitOrderEntity>(entityName: "LimitOrder")
            limitFetch.sortDescriptors = [NSSortDescriptor(key: "createdAt", ascending: false)]
            let limitItems = ((try? ctx.fetch(limitFetch)) ?? []).map { $0.toRecord() }

            let alertFetch = NSFetchRequest<PriceAlertEntity>(entityName: "PriceAlert")
            alertFetch.sortDescriptors = [NSSortDescriptor(key: "createdAt", ascending: false)]
            let alertItems = ((try? ctx.fetch(alertFetch)) ?? []).map { $0.toRecord() }

            let startFetch = NSFetchRequest<StartPriceEntity>(entityName: "StartPrice")
            var startPrices: [String: Decimal] = [:]
            for entity in (try? ctx.fetch(startFetch)) ?? [] {
                startPrices[entity.symbol] = entity.price.decimalValue
            }

            let accFetch = NSFetchRequest<AccountEntity>(entityName: "Account")
            let accountRecord = (try? ctx.fetch(accFetch))?.first?.toRecord()
                ?? AccountSummary(cash: startingCash, startingCash: startingCash, createdAt: Date())

            watchlistRelay.accept(watchItems)
            // One accept for the whole ledger, so no subscriber sees a fill's new positions with
            // the old orders or cash, or a reset's new account with the old positions.
            ledgerRelay.accept(PortfolioLedgerState(
                account: accountRecord,
                positions: posItems,
                orders: orderItems,
                limitOrders: limitItems,
                priceAlerts: alertItems,
                startPrices: startPrices
            ))
        }
    }
}
