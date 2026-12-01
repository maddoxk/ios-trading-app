import UIKit

final class StockDetailRouter: StockDetailRouterProtocol {

    weak var viewController: UIViewController?
    private let dependencies: AppDependencies

    init(dependencies: AppDependencies) {
        self.dependencies = dependencies
    }

    func presentTradeSheet(symbol: String, side: TradeSide) {
        let placeholder = UIViewController()
        placeholder.title = "\(side == .buy ? "Buy" : "Sell") \(symbol)"
        placeholder.view.backgroundColor = Theme.Color.surfaceGround
        let callout = MeridianCalloutView()
        callout.configure(
            severity: .info,
            title: "Order Entry",
            message: "Trade sheet and Core Data execution arrive in Milestone 4."
        )
        placeholder.view.addSubview(callout)
        callout.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            callout.topAnchor.constraint(equalTo: placeholder.view.safeAreaLayoutGuide.topAnchor, constant: Theme.Space.s4),
            callout.leadingAnchor.constraint(equalTo: placeholder.view.leadingAnchor, constant: Theme.Space.s4),
            callout.trailingAnchor.constraint(equalTo: placeholder.view.trailingAnchor, constant: -Theme.Space.s4)
        ])

        let nav = UINavigationController(rootViewController: placeholder)
        if let sheet = nav.sheetPresentationController {
            sheet.detents = [.medium()]
            sheet.prefersGrabberVisible = true
        }
        viewController?.present(nav, animated: true)
    }
}
