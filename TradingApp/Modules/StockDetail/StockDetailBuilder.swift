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
        let viewController = StockDetailViewController(symbol: symbol, presenter: presenter)
        presenter.view = viewController
        router.viewController = viewController
        return viewController
    }
}
