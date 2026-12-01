import UIKit

final class WatchlistRouter: WatchlistRouterProtocol {

    weak var viewController: UIViewController?
    private let dependencies: AppDependencies

    init(dependencies: AppDependencies) {
        self.dependencies = dependencies
    }

    func showStockDetail(for symbol: String) {
        let placeholder = UIViewController()
        placeholder.title = symbol
        placeholder.view.backgroundColor = Theme.Color.surfaceGround
        let callout = MeridianCalloutView()
        callout.configure(
            severity: .info,
            title: "\(symbol) Detail",
            message: "Candlestick chart and trading flow arrive in Milestone 3."
        )
        placeholder.view.addSubview(callout)
        callout.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            callout.topAnchor.constraint(equalTo: placeholder.view.safeAreaLayoutGuide.topAnchor, constant: Theme.Space.s4),
            callout.leadingAnchor.constraint(equalTo: placeholder.view.leadingAnchor, constant: Theme.Space.s4),
            callout.trailingAnchor.constraint(equalTo: placeholder.view.trailingAnchor, constant: -Theme.Space.s4)
        ])
        viewController?.navigationController?.pushViewController(placeholder, animated: true)
    }

    func presentAddTickerModal(presenter: WatchlistPresenterProtocol) {
        let addVC = WatchlistAddViewController(presenter: presenter)
        let nav = UINavigationController(rootViewController: addVC)
        if let sheet = nav.sheetPresentationController {
            sheet.detents = [.medium(), .large()]
            sheet.prefersGrabberVisible = true
        }
        viewController?.present(nav, animated: true)
    }
}
