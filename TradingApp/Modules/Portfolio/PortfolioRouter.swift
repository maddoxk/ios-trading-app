import UIKit

final class PortfolioRouter: PortfolioRouterProtocol {

    weak var viewController: UIViewController?
    private let dependencies: AppDependencies

    init(dependencies: AppDependencies) {
        self.dependencies = dependencies
    }

    func showStockDetail(for symbol: String) {
        let detailVC = StockDetailBuilder.build(symbol: symbol, dependencies: dependencies)
        viewController?.navigationController?.pushViewController(detailVC, animated: true)
    }

    func switchToWatchlistTab() {
        viewController?.tabBarController?.selectedIndex = 0
    }

    func presentGlossary(_ term: GlossaryKey, context: GlossaryExampleContext) {
        GlossaryRouting.present(term, context: context, from: viewController)
    }

    func presentPracticeAccount() {
        guard let viewController, viewController.presentedViewController == nil else { return }
        viewController.present(PracticeAccountBuilder.build(dependencies: dependencies), animated: true)
    }
}
