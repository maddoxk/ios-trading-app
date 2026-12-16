import UIKit

final class WatchlistRouter: WatchlistRouterProtocol {

    weak var viewController: UIViewController?
    private let dependencies: AppDependencies

    init(dependencies: AppDependencies) {
        self.dependencies = dependencies
    }

    func showStockDetail(for symbol: String) {
        let detailVC = StockDetailBuilder.build(symbol: symbol, dependencies: dependencies)
        viewController?.navigationController?.pushViewController(detailVC, animated: true)
    }

    func presentAddTickerModal(presenter: WatchlistPresenterProtocol) {
        let addVC = UIStoryboard(name: "Watchlist", bundle: nil)
            .instantiateViewController(identifier: "WatchlistAddViewController") { coder in
                WatchlistAddViewController(coder: coder, presenter: presenter)
            }
        let nav = UINavigationController(rootViewController: addVC)
        if let sheet = nav.sheetPresentationController {
            sheet.detents = [.medium(), .large()]
            sheet.prefersGrabberVisible = true
        }
        viewController?.present(nav, animated: true)
    }
}
