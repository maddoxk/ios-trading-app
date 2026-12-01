import Foundation
import RxRelay
import RxSwift
@testable import TradingApp

final class FakePortfolioRepository: PortfolioRepositoryProtocol {

    let watchlistRelay: BehaviorRelay<[WatchlistEntry]>
    let positionsRelay: BehaviorRelay<[PositionRecord]>
    let ordersRelay: BehaviorRelay<[OrderRecord]>
    let accountRelay: BehaviorRelay<AccountSummary>

    var addedSymbols: [String] = []
    var removedSymbols: [String] = []
    var executedRequests: [TradeRequest] = []
    var nextTradeResult: Single<OrderRecord>?

    var watchlist: Observable<[WatchlistEntry]> { watchlistRelay.asObservable() }
    var positions: Observable<[PositionRecord]> { positionsRelay.asObservable() }
    var orders: Observable<[OrderRecord]> { ordersRelay.asObservable() }
    var account: Observable<AccountSummary> { accountRelay.asObservable() }

    init(
        watchlist: [WatchlistEntry] = [],
        positions: [PositionRecord] = [],
        orders: [OrderRecord] = [],
        cash: Decimal = Decimal(10_000)
    ) {
        self.watchlistRelay = BehaviorRelay(value: watchlist)
        self.positionsRelay = BehaviorRelay(value: positions)
        self.ordersRelay = BehaviorRelay(value: orders)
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

    func executeTrade(_ request: TradeRequest) -> Single<OrderRecord> {
        executedRequests.append(request)
        if let nextTradeResult {
            return nextTradeResult
        }
        let order = OrderRecord(
            id: UUID(),
            symbol: request.symbol,
            side: request.side,
            shares: request.shares,
            price: request.price,
            filledAt: Date()
        )
        return .just(order)
    }
}
