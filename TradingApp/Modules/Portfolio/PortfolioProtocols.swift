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
    var positionsDriver: Driver<[PortfolioPositionViewModel]> { get }
    var pendingOrdersDriver: Driver<[PortfolioPendingOrderViewModel]> { get }
    var alertsDriver: Driver<[PortfolioAlertViewModel]> { get }
    var ordersDriver: Driver<[PortfolioOrderViewModel]> { get }

    func didSelectPosition(symbol: String)
    func didTapBrowseWatchlist()
    func cancelLimitOrder(id: UUID)
    func deletePriceAlert(id: UUID)
    func didTapInfo(_ key: GlossaryKey)
}

protocol PortfolioRouterProtocol: AnyObject {
    func showStockDetail(for symbol: String)
    func switchToWatchlistTab()
    func presentGlossary(_ term: GlossaryKey, context: GlossaryExampleContext)
}
