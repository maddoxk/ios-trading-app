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
    let quotesBySymbol: [String: Quote]
}

protocol PortfolioViewProtocol: AnyObject {}

protocol PortfolioInteractorProtocol: AnyObject {
    var portfolioSnapshot: Observable<PortfolioSnapshotData> { get }
}

protocol PortfolioPresenterProtocol: AnyObject {
    var summaryDriver: Driver<PortfolioSummaryViewModel> { get }
    var positionsDriver: Driver<[PortfolioPositionViewModel]> { get }
    var ordersDriver: Driver<[PortfolioOrderViewModel]> { get }

    func didSelectPosition(symbol: String)
    func didTapBrowseWatchlist()
}

protocol PortfolioRouterProtocol: AnyObject {
    func showStockDetail(for symbol: String)
    func switchToWatchlistTab()
}
