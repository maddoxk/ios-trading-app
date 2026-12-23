import Foundation
import RxCocoa
import RxRelay
import RxSwift

/// All user-facing copy for the screen, in one place so tests can pin it.
enum StoreRecoveryCopy {
    static let title = "We couldn't open your practice account"
    static let body = "Your saved practice account is still on this iPhone. Nothing has been deleted. You can try opening it again, or start a new practice account. If you start a new one, the old file is kept on this iPhone, not erased."
    static let tryAgainTitle = "Try again"
    static let tryAgainHint = "Tries to open your saved practice account again."
    static let tryingAgainLabel = "Trying again"
    static let retryFailedTitle = "Still couldn't open it."
    static let startNewHoldTitle = "Hold to start a new practice account"
    static let startNewLabel = "Start a new practice account"
    static let startNewHint = "Asks you to confirm first. Your old account file stays on this iPhone."
    static let startingNewTitle = "Starting a new practice account…"
    static let startNewFailedTitle = "Couldn't start a new practice account."
    static let startNewFailedMessage = "Nothing has been deleted. You can try again."
    static let alertTitle = "Start a new practice account?"
    static let alertMessage = "You'll start with fresh practice money. Your old account file stays on this iPhone but won't be opened."
    static let alertConfirmTitle = "Start new"
    static let alertCancelTitle = "Cancel"
    static let lockedOutBody = "Your saved practice account is still on this iPhone. Nothing has been deleted."
    static let lockedOutTitle = "Your practice account files couldn't be put back as they were."
    static let lockedOutMessage = "To protect them, the app won't open or change them."
}

final class StoreRecoveryPresenter: StoreRecoveryPresenterProtocol {

    private enum Phase: Equatable {
        case idle
        case busy(StoreRecoveryAction)
        case failed(StoreRecoveryAction)
        /// Files couldn't be put back safely. Final: no action is offered.
        case lockedOut
    }

    weak var view: StoreRecoveryViewProtocol?
    private let interactor: StoreRecoveryInteractorProtocol
    private let router: StoreRecoveryRouterProtocol
    private let disposeBag = DisposeBag()

    /// One relay, so each change draws exactly one state. Written only on main: from view
    /// callbacks and from Driver results.
    private let phaseRelay: BehaviorRelay<Phase>

    init(interactor: StoreRecoveryInteractorProtocol, router: StoreRecoveryRouterProtocol) {
        self.interactor = interactor
        self.router = router
        phaseRelay = BehaviorRelay(value: interactor.isLockedOut ? .lockedOut : .idle)
    }

    lazy var viewState: Driver<StoreRecoveryViewState> = {
        phaseRelay.asDriver()
            .map(Self.makeState)
            .distinctUntilChanged()
    }()

    private static func makeState(_ phase: Phase) -> StoreRecoveryViewState {
        let body = StoreRecoveryCopy.body
        switch phase {
        case .idle:
            return StoreRecoveryViewState(bodyText: body, showsActions: true, busyAction: nil, failureTitle: nil, failureMessage: nil)
        case .busy(let action):
            return StoreRecoveryViewState(bodyText: body, showsActions: true, busyAction: action, failureTitle: nil, failureMessage: nil)
        case .failed(.tryAgain):
            return StoreRecoveryViewState(
                bodyText: body, showsActions: true, busyAction: nil,
                failureTitle: StoreRecoveryCopy.retryFailedTitle, failureMessage: nil
            )
        case .failed(.startNew):
            return StoreRecoveryViewState(
                bodyText: body, showsActions: true, busyAction: nil,
                failureTitle: StoreRecoveryCopy.startNewFailedTitle,
                failureMessage: StoreRecoveryCopy.startNewFailedMessage
            )
        case .lockedOut:
            return StoreRecoveryViewState(
                bodyText: StoreRecoveryCopy.lockedOutBody, showsActions: false, busyAction: nil,
                failureTitle: StoreRecoveryCopy.lockedOutTitle,
                failureMessage: StoreRecoveryCopy.lockedOutMessage
            )
        }
    }

    /// Busy or locked out: either way, no new action may start.
    private var isBusy: Bool {
        switch phaseRelay.value {
        case .busy, .lockedOut: return true
        case .idle, .failed: return false
        }
    }

    func didTapTryAgain() {
        run(.tryAgain, interactor.retry)
    }

    func didRequestStartNew() {
        guard !isBusy else { return }
        router.presentConfirmation(
            title: StoreRecoveryCopy.alertTitle,
            message: StoreRecoveryCopy.alertMessage,
            confirmTitle: StoreRecoveryCopy.alertConfirmTitle,
            cancelTitle: StoreRecoveryCopy.alertCancelTitle
        ) { [weak self] in
            guard let self else { return }
            self.run(.startNew, self.interactor.startNewAccount)
        }
    }

    private func run(_ action: StoreRecoveryAction, _ work: () -> Single<PersistenceController>) {
        guard !isBusy else { return }
        // Busy clears any old line, so a repeat failure shows (and is announced) again.
        phaseRelay.accept(.busy(action))

        // The store opens off the main thread; the Driver brings the result back to main.
        work()
            .map { Result<PersistenceController, Error>.success($0) }
            .asDriver { .just(.failure($0)) }
            .drive(onNext: { [weak self] result in
                guard let self else { return }
                switch result {
                case .success(let persistence):
                    // Stay busy: this screen is replaced, and nothing may be pressed meanwhile.
                    self.router.showMainApp(persistence: persistence)
                case .failure(let error):
                    let lockedOut = (error as? StoreLoadError)?.isLockedOut == true
                    self.phaseRelay.accept(lockedOut ? .lockedOut : .failed(action))
                }
            })
            .disposed(by: disposeBag)
    }
}
