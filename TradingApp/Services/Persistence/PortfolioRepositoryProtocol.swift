import Foundation
import RxSwift

enum TradeSide: String, Codable, Sendable {
    case buy
    case sell
}

struct WatchlistEntry: Equatable, Sendable {
    let symbol: String
    let sortIndex: Int16
    let addedAt: Date
}

struct PositionRecord: Equatable, Sendable {
    let symbol: String
    let shares: Decimal
    let avgCost: Decimal
}

struct OrderRecord: Equatable, Sendable {
    let id: UUID
    let symbol: String
    let side: TradeSide
    let shares: Decimal
    let price: Decimal
    let filledAt: Date
}

struct AccountSummary: Equatable, Sendable {
    let cash: Decimal
    let startingCash: Decimal
    let createdAt: Date
}

struct TradeRequest: Equatable, Sendable {
    let symbol: String
    let side: TradeSide
    let shares: Decimal
    let price: Decimal
}

enum TradeError: LocalizedError, Equatable {
    case invalidShareQuantity
    case invalidPrice
    case insufficientBuyingPower(required: Decimal, available: Decimal)
    case insufficientShares(requested: Decimal, available: Decimal)
    case persistenceFailed(String)

    var errorDescription: String? {
        switch self {
        case .invalidShareQuantity:
            return "Enter a share quantity greater than zero."
        case .invalidPrice:
            return "Market quote is temporarily unavailable."
        case .insufficientBuyingPower(let required, let available):
            return "Order requires \(Formatters.currency(required)), but buying power is \(Formatters.currency(available))."
        case .insufficientShares(let requested, let available):
            return "Cannot sell \(Formatters.shares(requested)) shares with only \(Formatters.shares(available)) owned."
        case .persistenceFailed(let reason):
            return "Order could not be saved: \(reason)"
        }
    }
}

protocol PortfolioRepositoryProtocol: AnyObject {
    var watchlist: Observable<[WatchlistEntry]> { get }
    var positions: Observable<[PositionRecord]> { get }
    var orders: Observable<[OrderRecord]> { get }
    var account: Observable<AccountSummary> { get }

    func seedInitialWatchlistIfNeeded(defaultSymbols: [String])
    func addToWatchlist(symbol: String)
    func removeFromWatchlist(symbol: String)
    func executeTrade(_ request: TradeRequest) -> Single<OrderRecord>
}
