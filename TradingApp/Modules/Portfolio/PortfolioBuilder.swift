import UIKit

enum PortfolioBuilder {
    static func build(dependencies: AppDependencies) -> UIViewController {
        let interactor = PortfolioInteractor(
            marketSimulator: dependencies.marketSimulator,
            repository: dependencies.portfolioRepository
        )
        let router = PortfolioRouter(dependencies: dependencies)
        let presenter = PortfolioPresenter(interactor: interactor, router: router)
        let viewController = UIStoryboard(name: "Portfolio", bundle: nil)
            .instantiateViewController(identifier: "PortfolioViewController") { coder in
                PortfolioViewController(coder: coder, presenter: presenter)
            }
        presenter.view = viewController
        router.viewController = viewController
        return viewController
    }
}
