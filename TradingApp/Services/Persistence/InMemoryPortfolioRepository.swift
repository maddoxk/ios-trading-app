import Foundation
import RxRelay
import RxSwift

/// Lightweight in-memory repository used in previews or isolated flows.
final class InMemoryPortfolioRepository: PortfolioRepositoryProtocol {

    private let watchlistRelay: BehaviorRelay<[WatchlistEntry]>
    private let ledgerRelay: BehaviorRelay<PortfolioLedgerState>
    private var didSeedWatchlist = false
    private let startPriceProvider: PortfolioRepository.StartPriceProvider

    var watchlist: Observable<[WatchlistEntry]> { watchlistRelay.asObservable() }
    // Same shape as the Core Data repository: one ledger relay, per-field views of it.
    var ledger: Observable<PortfolioLedgerState> { ledgerRelay.asObservable() }
    var positions: Observable<[PositionRecord]> { ledgerRelay.map(\.positions).distinctUntilChanged() }
    var orders: Observable<[OrderRecord]> { ledgerRelay.map(\.orders).distinctUntilChanged() }
    var limitOrders: Observable<[LimitOrderRecord]> { ledgerRelay.map(\.limitOrders).distinctUntilChanged() }
    var priceAlerts: Observable<[PriceAlertRecord]> { ledgerRelay.map(\.priceAlerts).distinctUntilChanged() }
    var account: Observable<AccountSummary> { ledgerRelay.map(\.account).distinctUntilChanged() }

    /// `orders` seeds the order history (newest first, like the Core Data repository emits it).
    /// Like the Core Data repository, the account records `startPriceProvider`'s prices when it's
    /// created and again on every reset.
    init(
        startingCash: Decimal = Decimal(10_000),
        orders: [OrderRecord] = [],
        startPriceProvider: @escaping PortfolioRepository.StartPriceProvider = { [:] }
    ) {
        self.startPriceProvider = startPriceProvider
        self.watchlistRelay = BehaviorRelay(value: [])
        self.ledgerRelay = BehaviorRelay(value: PortfolioLedgerState(
            account: AccountSummary(cash: startingCash, startingCash: startingCash, createdAt: Date()),
            positions: [], orders: orders, limitOrders: [], priceAlerts: [],
            startPrices: Self.recordable(startPriceProvider())
        ))
    }

    /// Only prices above zero are recorded, as in the Core Data repository.
    private static func recordable(_ prices: [String: Decimal]) -> [String: Decimal] {
        prices.filter { $0.value > .zero }
    }

    func seedInitialWatchlistIfNeeded(defaultSymbols: [String]) {
        guard !didSeedWatchlist, watchlistRelay.value.isEmpty else { return }
        didSeedWatchlist = true
        let now = Date()
        let entries = defaultSymbols.enumerated().map { index, symbol in
            WatchlistEntry(symbol: symbol, sortIndex: Int16(index), addedAt: now)
        }
        watchlistRelay.accept(entries)
    }

    func addToWatchlist(symbol: String) {
        var current = watchlistRelay.value
        guard !current.contains(where: { $0.symbol == symbol }) else { return }
        let nextIndex = (current.map(\.sortIndex).max() ?? -1) + 1
        current.append(WatchlistEntry(symbol: symbol, sortIndex: nextIndex, addedAt: Date()))
        watchlistRelay.accept(current)
    }

    func removeFromWatchlist(symbol: String) {
        var current = watchlistRelay.value
        current.removeAll { $0.symbol == symbol }
        watchlistRelay.accept(current)
    }

    func reorderWatchlist(symbols: [String]) {
        let map = Dictionary(uniqueKeysWithValues: watchlistRelay.value.map { ($0.symbol, $0) })
        let reordered = symbols.enumerated().compactMap { index, sym -> WatchlistEntry? in
            guard let old = map[sym] else { return nil }
            return WatchlistEntry(symbol: old.symbol, sortIndex: Int16(index), addedAt: old.addedAt)
        }
        watchlistRelay.accept(reordered)
    }

    func executeTrade(_ request: TradeRequest) -> Single<OrderRecord> {
        .error(TradeError.persistenceFailed("In-memory stub"))
    }

    func placeLimitOrder(_ request: LimitOrderRequest) -> Single<LimitOrderRecord> {
        .error(TradeError.persistenceFailed("In-memory stub"))
    }

    func cancelLimitOrder(id: UUID) -> Single<Void> {
        .just(())
    }

    func fillLimitOrder(id: UUID, fillPrice: Decimal) -> Single<OrderRecord> {
        .error(TradeError.persistenceFailed("In-memory stub"))
    }

    func resetAccount(startingCash: Decimal) -> Single<AccountSummary> {
        guard startingCash > .zero else { return .error(TradeError.invalidStartingBalance) }
        let amount = startingCash.rounded(scale: 2)
        let summary = AccountSummary(cash: amount, startingCash: amount, createdAt: Date())
        // One value, like the Core Data repository. Price alerts are kept; start prices are replaced.
        ledgerRelay.accept(PortfolioLedgerState(
            account: summary, positions: [], orders: [], limitOrders: [],
            priceAlerts: ledgerRelay.value.priceAlerts,
            startPrices: Self.recordable(startPriceProvider())
        ))
        return .just(summary)
    }

    func createPriceAlert(symbol: String, targetPrice: Decimal, direction: AlertDirection) -> Single<PriceAlertRecord> {
        .error(TradeError.persistenceFailed("In-memory stub"))
    }

    func deletePriceAlert(id: UUID) {}
    func markPriceAlertTriggered(id: UUID, triggeredAt: Date) {}
}
