import Foundation
import RxRelay
import RxSwift

/// Lightweight in-memory repository used before Core Data persistence is wired in Milestone 4,
/// and useful for previews or isolated flows.
final class InMemoryPortfolioRepository: PortfolioRepositoryProtocol {

    private let watchlistRelay: BehaviorRelay<[WatchlistEntry]>
    private let positionsRelay: BehaviorRelay<[PositionRecord]>
    private let ordersRelay: BehaviorRelay<[OrderRecord]>
    private let accountRelay: BehaviorRelay<AccountSummary>
    private var didSeedWatchlist = false

    var watchlist: Observable<[WatchlistEntry]> { watchlistRelay.asObservable() }
    var positions: Observable<[PositionRecord]> { positionsRelay.asObservable() }
    var orders: Observable<[OrderRecord]> { ordersRelay.asObservable() }
    var account: Observable<AccountSummary> { accountRelay.asObservable() }

    init(startingCash: Decimal = Decimal(10_000)) {
        self.watchlistRelay = BehaviorRelay(value: [])
        self.positionsRelay = BehaviorRelay(value: [])
        self.ordersRelay = BehaviorRelay(value: [])
        self.accountRelay = BehaviorRelay(value: AccountSummary(
            cash: startingCash,
            startingCash: startingCash,
            createdAt: Date()
        ))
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

    func executeTrade(_ request: TradeRequest) -> Single<OrderRecord> {
        .error(TradeError.persistenceFailed("Core Data persistence pending"))
    }
}
