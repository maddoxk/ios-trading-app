import XCTest
import RxCocoa
import RxSwift
import RxTest
@testable import TradingApp

private final class FakeStoreRecoveryInteractor: StoreRecoveryInteractorProtocol {
    var isLockedOut = false
    private(set) var retryCount = 0
    private(set) var startNewCount = 0
    /// Completed by the test, so the in-between busy state can be observed.
    private var pendingObserver: ((SingleEvent<PersistenceController>) -> Void)?
    let persistence = PersistenceController(inMemory: true)

    func retry() -> Single<PersistenceController> {
        retryCount += 1
        return pending()
    }

    func startNewAccount() -> Single<PersistenceController> {
        startNewCount += 1
        return pending()
    }

    private func pending() -> Single<PersistenceController> {
        Single.create { [weak self] observer in
            self?.pendingObserver = observer
            return Disposables.create()
        }
    }

    func succeed() {
        pendingObserver?(.success(persistence))
    }

    func fail(step: StoreLoadError.Step = .retry) {
        pendingObserver?(.failure(StoreLoadError(step: step, underlying: NSError(domain: "test", code: 1))))
    }
}

private final class SpyStoreRecoveryRouter: StoreRecoveryRouterProtocol {
    var confirmations: [(title: String, message: String, confirmTitle: String, cancelTitle: String, onConfirm: () -> Void)] = []
    var shown: [PersistenceController] = []

    func presentConfirmation(
        title: String,
        message: String,
        confirmTitle: String,
        cancelTitle: String,
        onConfirm: @escaping () -> Void
    ) {
        confirmations.append((title, message, confirmTitle, cancelTitle, onConfirm))
    }

    func showMainApp(persistence: PersistenceController) {
        shown.append(persistence)
    }
}

final class StoreRecoveryPresenterTests: XCTestCase {

    private var scheduler: TestScheduler!
    private var disposeBag: DisposeBag!
    private var interactor: FakeStoreRecoveryInteractor!
    private var router: SpyStoreRecoveryRouter!

    override func setUp() {
        super.setUp()
        scheduler = TestScheduler(initialClock: 0)
        disposeBag = DisposeBag()
        interactor = FakeStoreRecoveryInteractor()
        router = SpyStoreRecoveryRouter()
    }

    /// Runs `body` with Drivers delivering on the test scheduler, and returns every state drawn.
    private func run(_ body: (StoreRecoveryPresenter) -> Void) -> [StoreRecoveryViewState] {
        var states: [StoreRecoveryViewState] = []
        SharingScheduler.mock(scheduler: scheduler) {
            let presenter = StoreRecoveryPresenter(interactor: interactor, router: router)
            let observer = scheduler.createObserver(StoreRecoveryViewState.self)
            presenter.viewState.drive(observer).disposed(by: disposeBag)
            body(presenter)
            scheduler.start()
            states = observer.events.compactMap { $0.value.element }
        }
        return states
    }

    /// A state with the normal body and both actions.
    private func state(busyAction: StoreRecoveryAction?, failureTitle: String?, failureMessage: String?) -> StoreRecoveryViewState {
        StoreRecoveryViewState(
            bodyText: StoreRecoveryCopy.body,
            showsActions: true,
            busyAction: busyAction,
            failureTitle: failureTitle,
            failureMessage: failureMessage
        )
    }

    private var idle: StoreRecoveryViewState { state(busyAction: nil, failureTitle: nil, failureMessage: nil) }

    private let lockedOut = StoreRecoveryViewState(
        bodyText: "Your saved practice account is still on this iPhone. Nothing has been deleted.",
        showsActions: false,
        busyAction: nil,
        failureTitle: "Your practice account files couldn't be put back as they were.",
        failureMessage: "To protect them, the app won't open or change them."
    )

    func testStartsIdleAndCopyIsPinned() {
        XCTAssertEqual(run { _ in }, [idle])

        XCTAssertEqual(StoreRecoveryCopy.title, "We couldn't open your practice account")
        XCTAssertEqual(
            StoreRecoveryCopy.body,
            "Your saved practice account is still on this iPhone. Nothing has been deleted. You can try opening it again, or start a new practice account. If you start a new one, the old file is kept on this iPhone, not erased."
        )
        XCTAssertEqual(StoreRecoveryCopy.tryAgainTitle, "Try again")
        XCTAssertEqual(StoreRecoveryCopy.tryAgainHint, "Tries to open your saved practice account again.")
        XCTAssertEqual(StoreRecoveryCopy.tryingAgainLabel, "Trying again")
        XCTAssertEqual(StoreRecoveryCopy.retryFailedTitle, "Still couldn't open it.")
        XCTAssertEqual(StoreRecoveryCopy.startNewHoldTitle, "Hold to start a new practice account")
        XCTAssertEqual(StoreRecoveryCopy.startNewLabel, "Start a new practice account")
        XCTAssertEqual(StoreRecoveryCopy.startNewHint, "Asks you to confirm first. Your old account file stays on this iPhone.")
        XCTAssertEqual(StoreRecoveryCopy.startingNewTitle, "Starting a new practice account…")
        XCTAssertEqual(StoreRecoveryCopy.startNewFailedTitle, "Couldn't start a new practice account.")
        XCTAssertEqual(StoreRecoveryCopy.startNewFailedMessage, "Nothing has been deleted. You can try again.")
        XCTAssertEqual(StoreRecoveryCopy.alertTitle, "Start a new practice account?")
        XCTAssertEqual(
            StoreRecoveryCopy.alertMessage,
            "You'll start with fresh practice money. Your old account file stays on this iPhone but won't be opened."
        )
        XCTAssertEqual(StoreRecoveryCopy.alertConfirmTitle, "Start new")
        XCTAssertEqual(StoreRecoveryCopy.alertCancelTitle, "Cancel")
        XCTAssertEqual(StoreRecoveryCopy.lockedOutBody, "Your saved practice account is still on this iPhone. Nothing has been deleted.")
        XCTAssertEqual(StoreRecoveryCopy.lockedOutTitle, "Your practice account files couldn't be put back as they were.")
        XCTAssertEqual(StoreRecoveryCopy.lockedOutMessage, "To protect them, the app won't open or change them.")
    }

    func testCopyIsCalmAndMakesNoClaims() {
        let text = [
            StoreRecoveryCopy.title, StoreRecoveryCopy.body, StoreRecoveryCopy.tryAgainTitle,
            StoreRecoveryCopy.tryAgainHint, StoreRecoveryCopy.tryingAgainLabel, StoreRecoveryCopy.retryFailedTitle,
            StoreRecoveryCopy.startNewHoldTitle, StoreRecoveryCopy.startNewLabel, StoreRecoveryCopy.startNewHint,
            StoreRecoveryCopy.startingNewTitle, StoreRecoveryCopy.startNewFailedTitle, StoreRecoveryCopy.startNewFailedMessage,
            StoreRecoveryCopy.alertTitle, StoreRecoveryCopy.alertMessage, StoreRecoveryCopy.alertConfirmTitle,
            StoreRecoveryCopy.alertCancelTitle, StoreRecoveryCopy.lockedOutBody, StoreRecoveryCopy.lockedOutTitle,
            StoreRecoveryCopy.lockedOutMessage
        ].joined(separator: " ")
        // No technical words or blame on screen, and nothing that sounds like the data is gone.
        XCTAssertEqual(
            CopyGuard.violations(in: text, alsoBanning: [
                "error", "database", "corrupt", "sqlite", "core data", "code", "failed", "lost", "erased forever", "real money"
            ]),
            [],
            text
        )
        XCTAssertTrue(StoreRecoveryCopy.body.contains("Nothing has been deleted."))
    }

    func testTryAgainSuccessShowsBusyThenRoutesToTheApp() throws {
        let states = run { presenter in
            scheduler.scheduleAt(10) { presenter.didTapTryAgain() }
            // A second tap and a Start new request while it runs are ignored.
            scheduler.scheduleAt(15) {
                presenter.didTapTryAgain()
                presenter.didRequestStartNew()
            }
            scheduler.scheduleAt(20) { self.interactor.succeed() }
        }

        XCTAssertEqual(states, [idle, state(busyAction: .tryAgain, failureTitle: nil, failureMessage: nil)])
        XCTAssertEqual(interactor.retryCount, 1)
        XCTAssertTrue(router.confirmations.isEmpty)
        XCTAssertEqual(router.shown.count, 1)
        XCTAssertTrue(router.shown.first === interactor.persistence)
        XCTAssertTrue(try XCTUnwrap(states.last).isBusy, "Stays busy while the app replaces this screen")
    }

    func testTryAgainFailureShowsTheStillCouldntOpenLineAndCanBeRetried() throws {
        let states = run { presenter in
            scheduler.scheduleAt(10) { presenter.didTapTryAgain() }
            scheduler.scheduleAt(20) { self.interactor.fail() }
            scheduler.scheduleAt(30) { presenter.didTapTryAgain() }
            scheduler.scheduleAt(40) { self.interactor.fail() }
        }

        let failed = state(busyAction: nil, failureTitle: "Still couldn't open it.", failureMessage: nil)
        let busy = state(busyAction: .tryAgain, failureTitle: nil, failureMessage: nil)
        // The line clears while retrying, so a repeat failure shows (and is announced) again.
        XCTAssertEqual(states, [idle, busy, failed, busy, failed])
        XCTAssertEqual(interactor.retryCount, 2)
        XCTAssertTrue(router.shown.isEmpty)
    }

    func testStartNewAsksFirstAndCancelDoesNothing() {
        let states = run { presenter in
            scheduler.scheduleAt(10) { presenter.didRequestStartNew() }
            // The alert's Cancel just closes it: onConfirm is never called.
        }

        XCTAssertEqual(router.confirmations.count, 1)
        XCTAssertEqual(router.confirmations[0].title, "Start a new practice account?")
        XCTAssertEqual(
            router.confirmations[0].message,
            "You'll start with fresh practice money. Your old account file stays on this iPhone but won't be opened."
        )
        XCTAssertEqual(router.confirmations[0].confirmTitle, "Start new")
        XCTAssertEqual(router.confirmations[0].cancelTitle, "Cancel")
        XCTAssertEqual(interactor.startNewCount, 0)
        XCTAssertEqual(states, [idle])
        XCTAssertTrue(router.shown.isEmpty)
    }

    func testStartNewRunsOnlyAfterTheAlertIsConfirmedThenRoutesToTheApp() {
        var countBeforeConfirm: Int?
        let states = run { presenter in
            scheduler.scheduleAt(10) { presenter.didRequestStartNew() }
            scheduler.scheduleAt(20) {
                countBeforeConfirm = self.interactor.startNewCount
                self.router.confirmations.first?.onConfirm()
            }
            scheduler.scheduleAt(30) { self.interactor.succeed() }
        }

        XCTAssertEqual(countBeforeConfirm, 0, "The hold alone starts nothing")
        XCTAssertEqual(interactor.startNewCount, 1)
        XCTAssertEqual(interactor.retryCount, 0)
        XCTAssertEqual(states, [idle, state(busyAction: .startNew, failureTitle: nil, failureMessage: nil)])
        XCTAssertEqual(router.shown.count, 1)
    }

    func testStartNewFailureSaysNothingWasDeleted() {
        let states = run { presenter in
            scheduler.scheduleAt(10) { presenter.didRequestStartNew() }
            scheduler.scheduleAt(20) { self.router.confirmations.first?.onConfirm() }
            scheduler.scheduleAt(30) { self.interactor.fail() }
        }

        XCTAssertEqual(states.last, state(
            busyAction: nil,
            failureTitle: "Couldn't start a new practice account.",
            failureMessage: "Nothing has been deleted. You can try again."
        ))
        XCTAssertTrue(router.shown.isEmpty)
    }

    func testAFailedRestoreLocksOutWithNoActionsAndIgnoresEveryLaterRequest() {
        let states = run { presenter in
            scheduler.scheduleAt(10) { presenter.didRequestStartNew() }
            scheduler.scheduleAt(20) { self.router.confirmations.first?.onConfirm() }
            scheduler.scheduleAt(30) { self.interactor.fail(step: .restore) }
            scheduler.scheduleAt(40) {
                presenter.didTapTryAgain()
                presenter.didRequestStartNew()
            }
        }

        XCTAssertEqual(states.last, lockedOut)
        XCTAssertEqual(interactor.retryCount, 0)
        XCTAssertEqual(interactor.startNewCount, 1)
        XCTAssertEqual(router.confirmations.count, 1, "No second alert once locked out")
        XCTAssertTrue(router.shown.isEmpty)
    }

    func testARefusalFromAnEarlierLockoutAlsoLocksOut() {
        let states = run { presenter in
            scheduler.scheduleAt(10) { presenter.didTapTryAgain() }
            scheduler.scheduleAt(20) { self.interactor.fail(step: .lockedOut) }
        }
        XCTAssertEqual(states.last, lockedOut)
    }

    func testStartsLockedOutWhenAnEarlierLaunchCouldntPutFilesBack() {
        interactor.isLockedOut = true
        let states = run { presenter in
            scheduler.scheduleAt(10) {
                presenter.didTapTryAgain()
                presenter.didRequestStartNew()
            }
        }
        XCTAssertEqual(states, [lockedOut])
        XCTAssertEqual(interactor.retryCount, 0)
        XCTAssertTrue(router.confirmations.isEmpty)
    }
}

final class StoreRecoveryInteractorTests: XCTestCase {

    func testRetryAndStartNewRunTheRecoveryOnTheWorkScheduler() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("StoreRecoveryInteractorTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        try Data("not a database".utf8).write(to: directory.appendingPathComponent("Model.sqlite"))

        let recovery = StoreRecovery(storeURL: directory.appendingPathComponent("Model.sqlite"))
        _ = recovery.open()
        let scheduler = TestScheduler(initialClock: 0)
        let interactor = StoreRecoveryInteractor(recovery: recovery, workScheduler: scheduler)
        XCTAssertFalse(interactor.isLockedOut)

        var retryEvents: [SingleEvent<PersistenceController>] = []
        var startNewEvents: [SingleEvent<PersistenceController>] = []
        let disposeBag = DisposeBag()
        interactor.retry().subscribe { retryEvents.append($0) }.disposed(by: disposeBag)
        XCTAssertTrue(retryEvents.isEmpty, "Nothing runs until the work scheduler does")
        scheduler.start()
        guard case .failure(let error as StoreLoadError) = retryEvents.first else {
            return XCTFail("A corrupt store still fails")
        }
        XCTAssertEqual(error.step, .retry)

        interactor.startNewAccount().subscribe { startNewEvents.append($0) }.disposed(by: disposeBag)
        scheduler.start()
        guard case .success(let persistence) = startNewEvents.first else {
            return XCTFail("A new store opens")
        }
        XCTAssertNil(persistence.loadError)
    }
}
