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
}

final class StoreRecoveryPresenter: StoreRecoveryPresenterProtocol {

    private enum Phase: Equatable {
        case idle
        case busy(StoreRecoveryAction)
        case failed(StoreRecoveryAction)
    }

    weak var view: StoreRecoveryViewProtocol?
    private let interactor: StoreRecoveryInteractorProtocol
    private let router: StoreRecoveryRouterProtocol
    private let disposeBag = DisposeBag()

    /// One relay, so each change draws exactly one state. Written only on main: from view
    /// callbacks and from Driver results.
    private let phaseRelay = BehaviorRelay<Phase>(value: .idle)

    init(interactor: StoreRecoveryInteractorProtocol, router: StoreRecoveryRouterProtocol) {
        self.interactor = interactor
        self.router = router
    }

    lazy var viewState: Driver<StoreRecoveryViewState> = {
        phaseRelay.asDriver()
            .map(Self.makeState)
            .distinctUntilChanged()
    }()

    private static func makeState(_ phase: Phase) -> StoreRecoveryViewState {
        switch phase {
        case .idle:
            return StoreRecoveryViewState(busyAction: nil, failureTitle: nil, failureMessage: nil)
        case .busy(let action):
            return StoreRecoveryViewState(busyAction: action, failureTitle: nil, failureMessage: nil)
        case .failed(.tryAgain):
            return StoreRecoveryViewState(busyAction: nil, failureTitle: StoreRecoveryCopy.retryFailedTitle, failureMessage: nil)
        case .failed(.startNew):
            return StoreRecoveryViewState(
                busyAction: nil,
                failureTitle: StoreRecoveryCopy.startNewFailedTitle,
                failureMessage: StoreRecoveryCopy.startNewFailedMessage
            )
        }
    }

    private var isBusy: Bool {
        if case .busy = phaseRelay.value { return true }
        return false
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
            .map { Optional($0) }
            .asDriver(onErrorJustReturn: nil)
            .drive(onNext: { [weak self] persistence in
                guard let self else { return }
                if let persistence {
                    // Stay busy: this screen is replaced, and nothing may be pressed meanwhile.
                    self.router.showMainApp(persistence: persistence)
                } else {
                    self.phaseRelay.accept(.failed(action))
                }
            })
            .disposed(by: disposeBag)
    }
}
