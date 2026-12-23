import Foundation
import RxRelay
import RxSwift
@testable import TradingApp

final class FakePortfolioRepository: PortfolioRepositoryProtocol {

    let watchlistRelay: BehaviorRelay<[WatchlistEntry]>
    let positionsRelay: BehaviorRelay<[PositionRecord]>
    let ordersRelay: BehaviorRelay<[OrderRecord]>
    let limitOrdersRelay: BehaviorRelay<[LimitOrderRecord]>
    let priceAlertsRelay: BehaviorRelay<[PriceAlertRecord]>
    let accountRelay: BehaviorRelay<AccountSummary>
    let startPricesRelay: BehaviorRelay<[String: Decimal]>

    var addedSymbols: [String] = []
    var removedSymbols: [String] = []
    var reorderedSymbolsHistory: [[String]] = []
    var executedRequests: [TradeRequest] = []
    var placedLimitRequests: [LimitOrderRequest] = []
    var cancelledLimitOrderIds: [UUID] = []
    var filledLimitOrderCalls: [(UUID, Decimal)] = []
    var createdAlerts: [(String, Decimal, AlertDirection)] = []
    var deletedAlertIds: [UUID] = []
    var triggeredAlertIds: [UUID] = []

    var nextTradeResult: Single<OrderRecord>?
    var nextLimitOrderResult: Single<LimitOrderRecord>?
    var nextFillLimitResult: Single<OrderRecord>?
    var resetRequests: [Decimal] = []
    /// When set, `resetAccount` returns this instead of resetting the relays.
    var nextResetResult: Single<AccountSummary>?

    var watchlist: Observable<[WatchlistEntry]> { watchlistRelay.asObservable() }
    /// Built from the separate relays, so tests can still change one field at a time.
    var ledger: Observable<PortfolioLedgerState> {
        Observable.combineLatest(accountRelay, positionsRelay, ordersRelay, limitOrdersRelay, priceAlertsRelay, startPricesRelay)
            .map(PortfolioLedgerState.init)
    }
    var positions: Observable<[PositionRecord]> { positionsRelay.asObservable() }
    var orders: Observable<[OrderRecord]> { ordersRelay.asObservable() }
    var limitOrders: Observable<[LimitOrderRecord]> { limitOrdersRelay.asObservable() }
    var priceAlerts: Observable<[PriceAlertRecord]> { priceAlertsRelay.asObservable() }
    var account: Observable<AccountSummary> { accountRelay.asObservable() }

    init(
        watchlist: [WatchlistEntry] = [],
        positions: [PositionRecord] = [],
        orders: [OrderRecord] = [],
        limitOrders: [LimitOrderRecord] = [],
        priceAlerts: [PriceAlertRecord] = [],
        cash: Decimal = Decimal(10_000),
        startPrices: [String: Decimal] = [:]
    ) {
        self.startPricesRelay = BehaviorRelay(value: startPrices)
        self.watchlistRelay = BehaviorRelay(value: watchlist)
        self.positionsRelay = BehaviorRelay(value: positions)
        self.ordersRelay = BehaviorRelay(value: orders)
        self.limitOrdersRelay = BehaviorRelay(value: limitOrders)
        self.priceAlertsRelay = BehaviorRelay(value: priceAlerts)
        self.accountRelay = BehaviorRelay(value: AccountSummary(
            cash: cash,
            startingCash: Decimal(10_000),
            createdAt: Date(timeIntervalSince1970: 1_700_000_000)
        ))
    }

    func seedInitialWatchlistIfNeeded(defaultSymbols: [String]) {
        guard watchlistRelay.value.isEmpty else { return }
        let entries = defaultSymbols.enumerated().map { idx, sym in
            WatchlistEntry(symbol: sym, sortIndex: Int16(idx), addedAt: Date())
        }
        watchlistRelay.accept(entries)
    }

    func addToWatchlist(symbol: String) {
        addedSymbols.append(symbol)
        var current = watchlistRelay.value
        guard !current.contains(where: { $0.symbol == symbol }) else { return }
        let nextIdx = (current.map(\.sortIndex).max() ?? -1) + 1
        current.append(WatchlistEntry(symbol: symbol, sortIndex: nextIdx, addedAt: Date()))
        watchlistRelay.accept(current)
    }

    func removeFromWatchlist(symbol: String) {
        removedSymbols.append(symbol)
        var current = watchlistRelay.value
        current.removeAll { $0.symbol == symbol }
        watchlistRelay.accept(current)
    }

    func reorderWatchlist(symbols: [String]) {
        reorderedSymbolsHistory.append(symbols)
        let map = Dictionary(uniqueKeysWithValues: watchlistRelay.value.map { ($0.symbol, $0) })
        let reordered = symbols.enumerated().compactMap { index, sym -> WatchlistEntry? in
            guard let old = map[sym] else { return nil }
            return WatchlistEntry(symbol: old.symbol, sortIndex: Int16(index), addedAt: old.addedAt)
        }
        watchlistRelay.accept(reordered)
    }

    func executeTrade(_ request: TradeRequest) -> Single<OrderRecord> {
        executedRequests.append(request)
        if let nextTradeResult {
            return nextTradeResult
        }
        return .just(OrderRecord(
            id: UUID(),
            symbol: request.symbol,
            side: request.side,
            shares: request.shares,
            price: request.price,
            filledAt: Date()
        ))
    }

    func placeLimitOrder(_ request: LimitOrderRequest) -> Single<LimitOrderRecord> {
        placedLimitRequests.append(request)
        if let nextLimitOrderResult {
            return nextLimitOrderResult
        }
        let record = LimitOrderRecord(
            id: UUID(),
            symbol: request.symbol,
            side: request.side,
            shares: request.shares,
            limitPrice: request.limitPrice,
            status: .pending,
            createdAt: Date(),
            filledAt: nil
        )
        var current = limitOrdersRelay.value
        current.insert(record, at: 0)
        limitOrdersRelay.accept(current)
        return .just(record)
    }

    func cancelLimitOrder(id: UUID) -> Single<Void> {
        cancelledLimitOrderIds.append(id)
        var current = limitOrdersRelay.value
        if let idx = current.firstIndex(where: { $0.id == id }) {
            let old = current[idx]
            current[idx] = LimitOrderRecord(
                id: old.id,
                symbol: old.symbol,
                side: old.side,
                shares: old.shares,
                limitPrice: old.limitPrice,
                status: .cancelled,
                createdAt: old.createdAt,
                filledAt: nil
            )
            limitOrdersRelay.accept(current)
        }
        return .just(())
    }

    func fillLimitOrder(id: UUID, fillPrice: Decimal) -> Single<OrderRecord> {
        filledLimitOrderCalls.append((id, fillPrice))
        if let nextFillLimitResult {
            return nextFillLimitResult
        }
        var current = limitOrdersRelay.value
        guard let idx = current.firstIndex(where: { $0.id == id }) else {
            return .error(TradeError.orderNotFound)
        }
        let old = current[idx]
        let now = Date()
        current[idx] = LimitOrderRecord(
            id: old.id,
            symbol: old.symbol,
            side: old.side,
            shares: old.shares,
            limitPrice: old.limitPrice,
            status: .filled,
            createdAt: old.createdAt,
            filledAt: now
        )
        limitOrdersRelay.accept(current)
        return .just(OrderRecord(
            id: UUID(),
            symbol: old.symbol,
            side: old.side,
            shares: old.shares,
            price: fillPrice,
            filledAt: now
        ))
    }

    func resetAccount(startingCash: Decimal) -> Single<AccountSummary> {
        resetRequests.append(startingCash)
        if let nextResetResult {
            return nextResetResult
        }
        let summary = AccountSummary(cash: startingCash, startingCash: startingCash, createdAt: Date())
        positionsRelay.accept([])
        ordersRelay.accept([])
        limitOrdersRelay.accept([])
        accountRelay.accept(summary)
        return .just(summary)
    }

    func createPriceAlert(symbol: String, targetPrice: Decimal, direction: AlertDirection) -> Single<PriceAlertRecord> {
        createdAlerts.append((symbol, targetPrice, direction))
        let record = PriceAlertRecord(
            id: UUID(),
            symbol: symbol,
            targetPrice: targetPrice,
            direction: direction,
            isActive: true,
            createdAt: Date(),
            triggeredAt: nil
        )
        var current = priceAlertsRelay.value
        current.insert(record, at: 0)
        priceAlertsRelay.accept(current)
        return .just(record)
    }

    func deletePriceAlert(id: UUID) {
        deletedAlertIds.append(id)
        var current = priceAlertsRelay.value
        current.removeAll { $0.id == id }
        priceAlertsRelay.accept(current)
    }

    func markPriceAlertTriggered(id: UUID, triggeredAt: Date) {
        triggeredAlertIds.append(id)
        var current = priceAlertsRelay.value
        if let idx = current.firstIndex(where: { $0.id == id }) {
            let old = current[idx]
            current[idx] = PriceAlertRecord(
                id: old.id,
                symbol: old.symbol,
                targetPrice: old.targetPrice,
                direction: old.direction,
                isActive: false,
                createdAt: old.createdAt,
                triggeredAt: triggeredAt
            )
            priceAlertsRelay.accept(current)
        }
    }
}
