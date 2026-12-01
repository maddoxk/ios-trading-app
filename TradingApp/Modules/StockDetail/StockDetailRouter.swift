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
}
