import UIKit

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {

    var window: UIWindow?
    private var dependencies: AppDependencies?

    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        guard let windowScene = scene as? UIWindowScene else { return }

        let deps = AppDependencies.live()
        self.dependencies = deps
        deps.marketSimulator.start()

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
    }

    func sceneDidDisconnect(_ scene: UIScene) {
        dependencies?.marketSimulator.stop()
    }
}
