import UIKit

final class StoreRecoveryRouter: StoreRecoveryRouterProtocol {

    weak var viewController: UIViewController?
    private let onRecovered: (PersistenceController) -> Void

    init(onRecovered: @escaping (PersistenceController) -> Void) {
        self.onRecovered = onRecovered
    }

    func presentConfirmation(
        title: String,
        message: String,
        confirmTitle: String,
        cancelTitle: String,
        onConfirm: @escaping () -> Void
    ) {
        guard let viewController, viewController.presentedViewController == nil else { return }
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        let cancel = UIAlertAction(title: cancelTitle, style: .cancel)
        alert.addAction(cancel)
        alert.addAction(UIAlertAction(title: confirmTitle, style: .destructive) { _ in onConfirm() })
        // Cancel is the default, so an accidental confirm never sets the old account aside.
        alert.preferredAction = cancel
        viewController.present(alert, animated: true)
    }

    func showMainApp(persistence: PersistenceController) {
        onRecovered(persistence)
    }
}
