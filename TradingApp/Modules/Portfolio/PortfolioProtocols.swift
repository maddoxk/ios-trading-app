import Foundation
import RxCocoa
import RxSwift

struct PortfolioSummaryViewModel: Equatable {
    let totalValueDecimal: Decimal
    let totalValueText: String
    let totalPnLText: String
    /// e.g. "Total return, up $100.00, 1.00 percent".
    let totalReturnAccessibilityLabel: String
    let isPositive: Bool
    let cashText: String
    let buyingPowerText: String
    let equitySeries: [Double]
    let accessibilitySummary: String
    /// e.g. "Realized from sales: +$12.40". Always shown, "$0.00" before the first sale.
    let realizedText: String
    /// e.g. "Realized from sales, made $12.40". Words instead of a "+" or "-" sign.
    let realizedAccessibilityLabel: String
    /// How the shares you hold moved today, e.g. "Up $12.34 (+0.52%)", "Down $3.10 (-0.13%)" or
    /// "No change". `nil` (the line is hidden) when nothing is held, so it never shows "$0.00".
    let todayText: String?
    /// Picks the glyph and its color. The words in `todayText` carry the meaning on their own.
    let todayTone: ChangeTone
    /// e.g. "Today, up $12.34, 0.52 percent". `nil` when `todayText` is.
    let todayAccessibilityLabel: String?
}

/// Whether an amount is up, down or flat to the cent: what a sale made, lost or broke even on,
/// and the direction of today's change.
enum ChangeTone: Equatable {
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
    /// Since-purchase gain or loss, shown under the "Since you bought" label.
    let pnlText: String
    let isPositive: Bool
    /// Shown under the "Today" label, e.g. "Up $2.40 (+1.20%)". `nil` without a quote.
    let todayText: String?
    let todayTone: ChangeTone
    /// The whole row in words, e.g. "AAPL, 10 shares, market value $1,100.00. Today, up $2.40,
    /// 1.20 percent. Since you bought, up $100.00, 10.00 percent."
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
    let realizedTone: ChangeTone?
    /// The whole row in words, e.g. "Sold 2 shares of AAPL at $190.00 each, $380.00 total. Made $12.40, up 8.30 percent. Mar 3, 14:05".
    let accessibilityLabel: String
}

/// The "If you'd spread it evenly" card. Neutral on purpose: it shows both values side by side,
/// with no difference, color or ranking.
struct EqualWeightComparisonViewModel: Equatable {
    struct Values: Equatable {
        /// e.g. "$10,420.00"
        let actualText: String
        /// e.g. "Spread across all 14 stocks"
        let referenceLabel: String
        /// e.g. "$10,310.00"
        let referenceText: String
    }

    /// `nil` when there's nothing to compare; `message` then says why.
    let values: Values?
    /// The explainer under the values, or the empty-state text when `values` is `nil`.
    let message: String
    /// The whole card in words, e.g. "If you'd spread it evenly. Your portfolio, 10420 dollars.
    /// Spread across all 14 stocks, 10310 dollars."
    let accessibilityLabel: String
}

struct PortfolioSnapshotData: Equatable {
    let account: AccountSummary
    let positions: [PositionRecord]
    let orders: [OrderRecord]
    let limitOrders: [LimitOrderRecord]
    let priceAlerts: [PriceAlertRecord]
    /// The account's start-day prices, from the same ledger value as `account`.
    let startPrices: [String: Decimal]
    let quotesBySymbol: [String: Quote]
    /// When the simulator's trading day began. Arrives with the quotes, so it always matches
    /// their `openPrice`.
    let dayStartedAt: Date
}

protocol PortfolioViewProtocol: AnyObject {}

protocol PortfolioInteractorProtocol: AnyObject {
    var portfolioSnapshot: Observable<PortfolioSnapshotData> { get }
    func cancelLimitOrder(id: UUID) -> Single<Void>
    func deletePriceAlert(id: UUID)
}

protocol PortfolioPresenterProtocol: AnyObject {
    var summaryDriver: Driver<PortfolioSummaryViewModel> { get }
    /// The equal-weight comparison, from the same snapshots as the summary.
    var equalWeightDriver: Driver<EqualWeightComparisonViewModel> { get }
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
