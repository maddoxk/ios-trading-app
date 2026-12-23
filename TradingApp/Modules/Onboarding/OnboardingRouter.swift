import UIKit

final class OnboardingRouter: OnboardingRouterProtocol {

    weak var viewController: UIViewController?

    func dismiss() {
        viewController?.dismiss(animated: !UIAccessibility.isReduceMotionEnabled) {
            // Let VoiceOver start again on the Watchlist now that it's on screen.
            UIAccessibility.post(notification: .screenChanged, argument: nil)
        }
    }
}
