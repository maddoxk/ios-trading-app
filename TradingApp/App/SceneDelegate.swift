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

        let watchlistPlaceholder = makePlaceholderController(
            title: "Watchlist",
            subtitle: "Live simulated market feed running."
        )
        let watchlistNav = UINavigationController(rootViewController: watchlistPlaceholder)
        watchlistNav.tabBarItem = UITabBarItem(
            title: "Watchlist",
            image: UIImage(systemName: "chart.line.uptrend.xyaxis"),
            tag: 0
        )

        let portfolioPlaceholder = makePlaceholderController(
            title: "Portfolio",
            subtitle: "Account ledger and positions."
        )
        let portfolioNav = UINavigationController(rootViewController: portfolioPlaceholder)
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

    private func makePlaceholderController(title: String, subtitle: String) -> UIViewController {
        let vc = UIViewController()
        vc.title = title
        vc.view.backgroundColor = Theme.Color.surfaceGround
        let empty = MeridianEmptyStateView()
        empty.configure(title: title, message: subtitle)
        vc.view.addSubview(empty)
        empty.pinToSafeArea(of: vc.view)
        return vc
    }
}
