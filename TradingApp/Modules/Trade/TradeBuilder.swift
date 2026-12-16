import UIKit

enum TradeBuilder {
    static func build(
        symbol: String,
        side: TradeSide,
        dependencies: AppDependencies
    ) -> UIViewController {
        let interactor = TradeInteractor(
            symbol: symbol,
            marketSimulator: dependencies.marketSimulator,
            repository: dependencies.portfolioRepository
        )
        let router = TradeRouter()
        let presenter = TradePresenter(
            symbol: symbol,
            side: side,
            interactor: interactor,
            router: router
        )
        let viewController = UIStoryboard(name: "Trade", bundle: nil)
            .instantiateViewController(identifier: "TradeViewController") { coder in
                TradeViewController(coder: coder, presenter: presenter)
            }
        presenter.view = viewController
        router.viewController = viewController
        return viewController
    }
}
