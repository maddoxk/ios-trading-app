import UIKit

enum PortfolioBuilder {
    static func build(dependencies: AppDependencies) -> UIViewController {
        let interactor = PortfolioInteractor(
            marketSimulator: dependencies.marketSimulator,
            repository: dependencies.portfolioRepository
        )
        let router = PortfolioRouter(dependencies: dependencies)
        let presenter = PortfolioPresenter(interactor: interactor, router: router)
        let viewController = PortfolioViewController(presenter: presenter)
        presenter.view = viewController
        router.viewController = viewController
        return viewController
    }
}
