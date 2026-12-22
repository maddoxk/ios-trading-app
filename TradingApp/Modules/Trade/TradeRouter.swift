import UIKit

final class TradeRouter: TradeRouterProtocol {

    weak var viewController: UIViewController?

    func presentGlossary(_ term: GlossaryKey, context: GlossaryExampleContext) {
        // Stacks on top of the trade sheet; dismissing it leaves the order form untouched.
        GlossaryRouting.present(term, context: context, from: viewController)
    }

    func dismiss() {
        viewController?.dismiss(animated: true)
    }
}
