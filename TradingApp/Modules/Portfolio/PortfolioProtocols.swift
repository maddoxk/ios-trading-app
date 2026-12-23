import Foundation
import RxCocoa
import RxSwift

struct PortfolioSummaryViewModel: Equatable {
    let totalValueDecimal: Decimal
    let totalValueText: String
    let totalPnLText: String
    let isPositive: Bool
    let cashText: String
    let buyingPowerText: String
    let equitySeries: [Double]
    let accessibilitySummary: String
    /// e.g. "Realized from sales: +$12.40". Always shown, "$0.00" before the first sale.
    let realizedText: String
    /// e.g. "Realized from sales, made $12.40". Words instead of a "+" or "-" sign.
    let realizedAccessibilityLabel: String
}

/// Whether a sale made money, lost money, or broke even (to the cent).
enum RealizedTone: Equatable {
    case gain
    case loss
    case even
}

/// Palette slot for an allocation slice. The view maps it to `Theme.Color.vizN`,
/// so the presenter stays free of UIKit.
enum AllocationSwatch: Int, Equatable, CaseIterable {
    case viz1 = 1, viz2, viz3, viz4, viz5, viz6, viz7, viz8, viz9
}

struct PortfolioAllocationSliceViewModel: Equatable {
    let name: String
    let swatch: AllocationSwatch
    /// Whole-number share of the total, used to size the bar segment.
    let percent: Int
    /// e.g. "42%". A real holding that rounds to 0 reads "<1%" instead.
    let percentText: String
    let valueText: String
    /// e.g. "Technology, 42 percent, $4,210.00".
    let accessibilityLabel: String
}

struct PortfolioAllocationViewModel: Equatable {
    let slices: [PortfolioAllocationSliceViewModel]
    let insightText: String
    /// One summary for the whole bar, e.g. "Technology 42 percent, Cash 58 percent".
    let barAccessibilityValue: String
}

struct PortfolioPositionViewModel: Equatable {
    let symbol: String
    let sharesAndCostText: String
    let marketValueText: String
    let pnlText: String
    let isPositive: Bool
    let accessibilityLabel: String
}

struct PortfolioPendingOrderViewModel: Equatable {
    let id: UUID
    let symbol: String
    let side: TradeSide
    let sideBadgeText: String
    let detailText: String
    let limitPriceText: String
}

struct PortfolioAlertViewModel: Equatable {
    let id: UUID
    let symbol: String
    let directionText: String
    let targetPriceText: String
    let isActive: Bool
    let statusText: String
}

struct PortfolioOrderViewModel: Equatable {
    let id: UUID
    let symbol: String
    let side: TradeSide
    let sideBadgeText: String
    let detailText: String
    let totalText: String
    let timestampText: String
    /// Sells only, e.g. "Made $12.40 (+8.30%)", "Lost $5.10 (-3.20%)" or "Broke even". `nil` for buys.
    let realizedText: String?
    /// Sells only. The word and sign in `realizedText` carry the meaning; this only picks the color.
    let realizedTone: RealizedTone?
    /// The whole row in words, e.g. "Sold 2 shares of AAPL at $190.00 each, $380.00 total. Made $12.40, up 8.30 percent. Mar 3, 14:05".
    let accessibilityLabel: String
}

struct PortfolioSnapshotData: Equatable {
    let account: AccountSummary
    let positions: [PositionRecord]
    let orders: [OrderRecord]
    let limitOrders: [LimitOrderRecord]
    let priceAlerts: [PriceAlertRecord]
    let quotesBySymbol: [String: Quote]
}

protocol PortfolioViewProtocol: AnyObject {}

protocol PortfolioInteractorProtocol: AnyObject {
    var portfolioSnapshot: Observable<PortfolioSnapshotData> { get }
    func cancelLimitOrder(id: UUID) -> Single<Void>
    func deletePriceAlert(id: UUID)
}

protocol PortfolioPresenterProtocol: AnyObject {
    var summaryDriver: Driver<PortfolioSummaryViewModel> { get }
    /// Sector mix, throttled to at most one update per second.
    var allocationDriver: Driver<PortfolioAllocationViewModel> { get }
    var positionsDriver: Driver<[PortfolioPositionViewModel]> { get }
    var pendingOrdersDriver: Driver<[PortfolioPendingOrderViewModel]> { get }
    var alertsDriver: Driver<[PortfolioAlertViewModel]> { get }
    var ordersDriver: Driver<[PortfolioOrderViewModel]> { get }

    func didSelectPosition(symbol: String)
    func didTapBrowseWatchlist()
    func cancelLimitOrder(id: UUID)
    func deletePriceAlert(id: UUID)
    func didTapInfo(_ key: GlossaryKey)
    func didTapPracticeAccount()
}

protocol PortfolioRouterProtocol: AnyObject {
    func showStockDetail(for symbol: String)
    func switchToWatchlistTab()
    func presentGlossary(_ term: GlossaryKey, context: GlossaryExampleContext)
    func presentPracticeAccount()
}
