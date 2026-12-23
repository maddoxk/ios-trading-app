import UIKit

enum StoreRecoveryBuilder {
    /// The full-screen "couldn't open your practice account" state. `onRecovered` gets the store
    /// once "Try again" or "Start a new practice account" opens one, on the main thread.
    static func build(
        recovery: StoreRecovery,
        onRecovered: @escaping (PersistenceController) -> Void
    ) -> UIViewController {
        let interactor = StoreRecoveryInteractor(recovery: recovery)
        let router = StoreRecoveryRouter(onRecovered: onRecovered)
        let presenter = StoreRecoveryPresenter(interactor: interactor, router: router)
        let viewController = StoreRecoveryViewController(presenter: presenter)
        presenter.view = viewController
        router.viewController = viewController
        return viewController
    }
}
