import UIKit

final class PracticeAccountRouter: PracticeAccountRouterProtocol {

    weak var viewController: UIViewController?

    func presentConfirmation(title: String, message: String, confirmTitle: String, onConfirm: @escaping () -> Void) {
        guard let viewController, viewController.presentedViewController == nil else { return }
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        let cancel = UIAlertAction(title: PracticeAccountCopy.cancelTitle, style: .cancel)
        alert.addAction(cancel)
        alert.addAction(UIAlertAction(title: confirmTitle, style: .destructive) { _ in onConfirm() })
        // Cancel is the default, so an accidental confirm never erases the account.
        alert.preferredAction = cancel
        viewController.present(alert, animated: true)
    }

    func finishReset(toastTitle: String, toastMessage: String, announcement: String) {
        // Capture the window first: once dismissed, the sheet is no longer in it.
        let window = viewController?.view.window
        let showResult = {
            AppToastBanner.show(in: window, severity: .success, title: toastTitle, message: toastMessage)
            // Give VoiceOver a moment to settle on the Portfolio screen so the announcement isn't cut off.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                UIAccessibility.post(notification: .announcement, argument: announcement)
            }
        }
        guard let viewController else {
            showResult()
            return
        }
        viewController.dismiss(animated: !UIAccessibility.isReduceMotionEnabled, completion: showResult)
    }

    func dismiss() {
        viewController?.dismiss(animated: true)
    }

    func presentGlossary(_ term: GlossaryKey, context: GlossaryExampleContext) {
        GlossaryRouting.present(term, context: context, from: viewController)
    }
}
