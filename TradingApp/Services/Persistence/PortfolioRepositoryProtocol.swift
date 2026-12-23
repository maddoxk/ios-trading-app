import Foundation
import RxSwift

enum TradeSide: String, Codable, Sendable {
    case buy
    case sell
}

enum OrderType: String, CaseIterable, Sendable {
    case market = "Market"
    case limit = "Limit"
}

enum LimitOrderStatus: String, Codable, Sendable {
    case pending
    case filled
    case cancelled
}

enum AlertDirection: String, Codable, CaseIterable, Sendable {
    case above
    case below

    var label: String {
        switch self {
        case .above: return "Above"
        case .below: return "Below"
        }
    }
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

struct LimitOrderRecord: Equatable, Sendable {
    let id: UUID
    let symbol: String
    let side: TradeSide
    let shares: Decimal
    let limitPrice: Decimal
    let status: LimitOrderStatus
    let createdAt: Date
    let filledAt: Date?
}

struct PriceAlertRecord: Equatable, Sendable {
    let id: UUID
    let symbol: String
    let targetPrice: Decimal
    let direction: AlertDirection
    let isActive: Bool
    let createdAt: Date
    let triggeredAt: Date?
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

struct LimitOrderRequest: Equatable, Sendable {
    let symbol: String
    let side: TradeSide
    let shares: Decimal
    let limitPrice: Decimal
}

enum TradeError: LocalizedError, Equatable {
    case invalidShareQuantity
    case invalidPrice
    case insufficientBuyingPower(required: Decimal, available: Decimal)
    case insufficientShares(requested: Decimal, available: Decimal)
    case orderNotFound
    case invalidStartingBalance
    case persistenceFailed(String)

    var errorDescription: String? {
        switch self {
        case .invalidShareQuantity:
            return "Enter a share quantity greater than zero."
        case .invalidPrice:
            return "Enter a valid price greater than zero."
        case .insufficientBuyingPower(let required, let available):
            return "Order requires \(Formatters.currency(required)), but buying power is \(Formatters.currency(available))."
        case .insufficientShares(let requested, let available):
            return "Cannot sell \(Formatters.shares(requested)) shares with only \(Formatters.shares(available)) owned."
        case .orderNotFound:
            return "The order is no longer active."
        case .invalidStartingBalance:
            return "Choose a starting balance greater than zero."
        case .persistenceFailed(let reason):
            return "Order could not be saved: \(reason)"
        }
    }
}

/// Everything the account's ledger holds, read in one pass and published as one value, so a
/// subscriber never sees new positions with an old order list or an old account.
struct PortfolioLedgerState: Equatable, Sendable {
    let account: AccountSummary
    let positions: [PositionRecord]
    let orders: [OrderRecord]
    let limitOrders: [LimitOrderRecord]
    let priceAlerts: [PriceAlertRecord]
    /// Each ticker's price when this account started or was last reset, recorded in the same
    /// save as the account. Empty for accounts created before start prices were recorded.
    let startPrices: [String: Decimal]
}

protocol PortfolioRepositoryProtocol: AnyObject {
    var watchlist: Observable<[WatchlistEntry]> { get }
    /// One consistent ledger value per change. Combine this rather than the per-field streams
    /// below when several fields must agree with each other.
    var ledger: Observable<PortfolioLedgerState> { get }
    var positions: Observable<[PositionRecord]> { get }
    var orders: Observable<[OrderRecord]> { get }
    var limitOrders: Observable<[LimitOrderRecord]> { get }
    var priceAlerts: Observable<[PriceAlertRecord]> { get }
    var account: Observable<AccountSummary> { get }

    func seedInitialWatchlistIfNeeded(defaultSymbols: [String])
    func addToWatchlist(symbol: String)
    func removeFromWatchlist(symbol: String)
    func reorderWatchlist(symbols: [String])

    func executeTrade(_ request: TradeRequest) -> Single<OrderRecord>
    func placeLimitOrder(_ request: LimitOrderRequest) -> Single<LimitOrderRecord>
    func cancelLimitOrder(id: UUID) -> Single<Void>
    func fillLimitOrder(id: UUID, fillPrice: Decimal) -> Single<OrderRecord>

    /// Starts the practice account over: cash and starting cash become `startingCash`,
    /// `createdAt` becomes now, every position, order and limit order is deleted, and the start
    /// prices are replaced with the prices at the time of the reset.
    /// The watchlist and price alerts are kept. Atomic: on failure nothing changes.
    /// Fails with `TradeError.invalidStartingBalance` unless `startingCash > 0`.
    func resetAccount(startingCash: Decimal) -> Single<AccountSummary>

    func createPriceAlert(symbol: String, targetPrice: Decimal, direction: AlertDirection) -> Single<PriceAlertRecord>
    func deletePriceAlert(id: UUID)
    func markPriceAlertTriggered(id: UUID, triggeredAt: Date)
}
