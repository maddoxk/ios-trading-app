import Foundation
import RxCocoa
import RxSwift

struct StoreRecoveryViewState: Equatable {
    let bodyText: String
    /// False once the files couldn't be put back safely: nothing may touch them then.
    let showsActions: Bool
    /// Which action is running, so only its button shows progress. Both are disabled meanwhile.
    let busyAction: StoreRecoveryAction?
    /// The line shown after an attempt failed, or nil.
    let failureTitle: String?
    let failureMessage: String?

    var isBusy: Bool { busyAction != nil }
}

enum StoreRecoveryAction: Equatable {
    case tryAgain
    case startNew
}

protocol StoreRecoveryViewProtocol: AnyObject {}

protocol StoreRecoveryInteractorProtocol: AnyObject {
    /// True once files couldn't be put back safely (this launch or an earlier one).
    var isLockedOut: Bool { get }
    /// Opens the saved practice account again. Emits on any thread.
    func retry() -> Single<PersistenceController>
    /// Moves the old files aside and opens a new, empty store. Emits on any thread.
    func startNewAccount() -> Single<PersistenceController>
}

protocol StoreRecoveryPresenterProtocol: AnyObject {
    var viewState: Driver<StoreRecoveryViewState> { get }

    func didTapTryAgain()
    /// The hold finished, or VoiceOver / Switch Control activated the button: confirm with an alert.
    func didRequestStartNew()
}

protocol StoreRecoveryRouterProtocol: AnyObject {
    /// Standard destructive alert with Cancel as the default action. Cancel does nothing.
    func presentConfirmation(
        title: String,
        message: String,
        confirmTitle: String,
        cancelTitle: String,
        onConfirm: @escaping () -> Void
    )
    /// Replaces this screen with the normal app, built on the store that opened.
    func showMainApp(persistence: PersistenceController)
}
