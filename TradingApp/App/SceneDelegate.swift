import RxSwift
import UIKit

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {

    var window: UIWindow?
    private var dependencies: AppDependencies?
    private let disposeBag = DisposeBag()

    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        guard let windowScene = scene as? UIWindowScene else { return }

        let deps = AppDependencies.live()
        self.dependencies = deps
        deps.marketSimulator.start()
        deps.limitOrderMatcher.start()
        deps.priceAlertMonitor.start()

        let watchlistVC = WatchlistBuilder.build(dependencies: deps)
        let watchlistNav = UINavigationController(rootViewController: watchlistVC)
        watchlistNav.tabBarItem = UITabBarItem(
            title: "Watchlist",
            image: UIImage(systemName: "chart.line.uptrend.xyaxis"),
            tag: 0
        )

        let portfolioVC = PortfolioBuilder.build(dependencies: deps)
        let portfolioNav = UINavigationController(rootViewController: portfolioVC)
        portfolioNav.tabBarItem = UITabBarItem(
            title: "Portfolio",
            image: UIImage(systemName: "briefcase"),
            tag: 1
        )

        let tabBarController = UITabBarController()
        tabBarController.viewControllers = [watchlistNav, portfolioNav]

        let window = UIWindow(windowScene: windowScene)
        window.rootViewController = tabBarController
        window.makeKeyAndVisible()
        self.window = window

        // First launch only: the welcome covers the Watchlist until it's skipped or finished.
        // Unanimated, so the Watchlist never flashes behind it.
        if let welcome = OnboardingBuilder.buildIfNeeded(dependencies: deps) {
            tabBarController.present(welcome, animated: false)
        }

        bindLiveNotifications(deps: deps)
    }

    func sceneDidDisconnect(_ scene: UIScene) {
        dependencies?.marketSimulator.stop()
        dependencies?.limitOrderMatcher.stop()
        dependencies?.priceAlertMonitor.stop()
    }

    private func bindLiveNotifications(deps: AppDependencies) {
        deps.limitOrderMatcher.filledOrders
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] order in
                let verb = order.side == .buy ? "Bought" : "Sold"
                AppToastBanner.show(
                    in: self?.window,
                    severity: .success,
                    title: "Limit Order Filled",
                    message: "\(verb) \(Formatters.sharesLabel(order.shares)) of \(order.symbol) at \(Formatters.currency(order.price))."
                )
            })
            .disposed(by: disposeBag)

        deps.priceAlertMonitor.triggeredAlerts
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] triggered in
                AppToastBanner.show(
                    in: self?.window,
                    severity: .info,
                    title: "\(triggered.alert.symbol) Price Alert",
                    message: "Crossed \(triggered.alert.direction.label.lowercased()) \(Formatters.currency(triggered.alert.targetPrice)) at \(Formatters.currency(triggered.triggeredPrice))."
                )
            })
            .disposed(by: disposeBag)
    }
}
