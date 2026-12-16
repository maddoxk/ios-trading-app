import UIKit

enum WatchlistBuilder {
    static func build(dependencies: AppDependencies) -> UIViewController {
        let interactor = WatchlistInteractor(
            marketSimulator: dependencies.marketSimulator,
            repository: dependencies.portfolioRepository
        )
        let router = WatchlistRouter(dependencies: dependencies)
        let presenter = WatchlistPresenter(interactor: interactor, router: router)
        let viewController = UIStoryboard(name: "Watchlist", bundle: nil)
            .instantiateViewController(identifier: "WatchlistViewController") { coder in
                WatchlistViewController(coder: coder, presenter: presenter)
            }

        presenter.view = viewController
        router.viewController = viewController
        return viewController
    }
}
