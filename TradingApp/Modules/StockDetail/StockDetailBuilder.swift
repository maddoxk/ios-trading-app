import UIKit

enum StockDetailBuilder {
    static func build(symbol: String, dependencies: AppDependencies) -> UIViewController {
        let interactor = StockDetailInteractor(
            symbol: symbol,
            marketSimulator: dependencies.marketSimulator,
            repository: dependencies.portfolioRepository
        )
        let router = StockDetailRouter(dependencies: dependencies)
        let presenter = StockDetailPresenter(
            symbol: symbol,
            interactor: interactor,
            router: router
        )
        let viewController = UIStoryboard(name: "StockDetail", bundle: nil)
            .instantiateViewController(identifier: "StockDetailViewController") { coder in
                StockDetailViewController(coder: coder, symbol: symbol, presenter: presenter)
            }
        presenter.view = viewController
        router.viewController = viewController
        return viewController
    }
}
