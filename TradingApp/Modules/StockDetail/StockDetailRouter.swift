import UIKit

final class StockDetailRouter: StockDetailRouterProtocol {

    weak var viewController: UIViewController?
    private let dependencies: AppDependencies

    init(dependencies: AppDependencies) {
        self.dependencies = dependencies
    }

    func presentTradeSheet(symbol: String, side: TradeSide) {
        let tradeVC = TradeBuilder.build(symbol: symbol, side: side, dependencies: dependencies)
        let nav = UINavigationController(rootViewController: tradeVC)
        if let sheet = nav.sheetPresentationController {
            sheet.detents = [.medium(), .large()]
            sheet.selectedDetentIdentifier = .medium
            sheet.prefersGrabberVisible = true
        }
        viewController?.present(nav, animated: true)
    }

    func presentPriceAlertSheet(symbol: String) {
        let alertVC = PriceAlertSheetViewController(
            symbol: symbol,
            marketSimulator: dependencies.marketSimulator,
            repository: dependencies.portfolioRepository,
            notificationDeliverer: dependencies.notificationDeliverer
        )
        let nav = UINavigationController(rootViewController: alertVC)
        if let sheet = nav.sheetPresentationController {
            sheet.detents = [.medium(), .large()]
            sheet.selectedDetentIdentifier = .medium
            sheet.prefersGrabberVisible = true
        }
        viewController?.present(nav, animated: true)
    }
}
