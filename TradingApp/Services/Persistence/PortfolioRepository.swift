import CoreData
import Foundation
import RxRelay
import RxSwift

/// Core Data-backed implementation of `PortfolioRepositoryProtocol`.
/// Reads on `viewContext` and executes writes atomically on background contexts.
final class PortfolioRepository: PortfolioRepositoryProtocol {

    private let persistence: PersistenceController
    private let startingCash: Decimal

    private let watchlistRelay = BehaviorRelay<[WatchlistEntry]>(value: [])
    private let positionsRelay = BehaviorRelay<[PositionRecord]>(value: [])
    private let ordersRelay = BehaviorRelay<[OrderRecord]>(value: [])
    private let accountRelay: BehaviorRelay<AccountSummary>

    var watchlist: Observable<[WatchlistEntry]> { watchlistRelay.asObservable() }
    var positions: Observable<[PositionRecord]> { positionsRelay.asObservable() }
    var orders: Observable<[OrderRecord]> { ordersRelay.asObservable() }
    var account: Observable<AccountSummary> { accountRelay.asObservable() }

    init(
        persistenceController: PersistenceController,
        startingCash: Decimal = Decimal(10_000)
    ) {
        self.persistence = persistenceController
        self.startingCash = startingCash
        self.accountRelay = BehaviorRelay(value: AccountSummary(
            cash: startingCash,
            startingCash: startingCash,
            createdAt: Date()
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
            if bg.hasChanges {
                try? bg.save()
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

    func executeTrade(_ request: TradeRequest) -> Single<OrderRecord> {
        Single.create { [weak self] single in
            guard let self else {
                single(.failure(TradeError.persistenceFailed("Repository deallocated")))
                return Disposables.create()
            }

            let bg = self.persistence.newBackgroundContext()
            bg.perform {
                do {
                    let accountEntity = try self.fetchOrCreateAccount(in: bg)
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
                        bg.rollback()
                        single(.failure(validationError))
                        return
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

                    let record = orderEntity.toRecord()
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

    // MARK: - Private Helpers

    private func seedAccountIfNeededSync() {
        let bg = persistence.newBackgroundContext()
        bg.performAndWait {
            _ = try? fetchOrCreateAccount(in: bg)
            if bg.hasChanges {
                try? bg.save()
            }
        }
    }

    private func fetchOrCreateAccount(in context: NSManagedObjectContext) throws -> AccountEntity {
        let fetch = NSFetchRequest<AccountEntity>(entityName: "Account")
        if let existing = try context.fetch(fetch).first {
            return existing
        }
        let account = NSEntityDescription.insertNewObject(
            forEntityName: "Account",
            into: context
        ) as! AccountEntity
        account.cash = NSDecimalNumber(decimal: startingCash)
        account.startingCash = NSDecimalNumber(decimal: startingCash)
        account.createdAt = Date()
        return account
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

            let accFetch = NSFetchRequest<AccountEntity>(entityName: "Account")
            let accountRecord = (try? ctx.fetch(accFetch))?.first?.toRecord()
                ?? AccountSummary(cash: startingCash, startingCash: startingCash, createdAt: Date())

            watchlistRelay.accept(watchItems)
            positionsRelay.accept(posItems)
            ordersRelay.accept(orderItems)
            accountRelay.accept(accountRecord)
        }
    }
}
