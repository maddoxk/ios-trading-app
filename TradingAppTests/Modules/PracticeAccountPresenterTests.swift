import XCTest
import RxCocoa
import RxRelay
import RxSwift
import RxTest
@testable import TradingApp

private final class FakePracticeAccountInteractor: PracticeAccountInteractorProtocol {
    let accountRelay: BehaviorRelay<AccountSummary>
    var account: Observable<AccountSummary> { accountRelay.asObservable() }

    var resetRequests: [Decimal] = []
    /// Completed by the test, so the in-between "resetting" state can be observed.
    private var pendingObserver: ((SingleEvent<AccountSummary>) -> Void)?

    init(startingCash: Decimal = Decimal(10_000)) {
        accountRelay = BehaviorRelay(value: AccountSummary(
            cash: Decimal(9_123),
            startingCash: startingCash,
            createdAt: Date(timeIntervalSince1970: 1_766_491_200) // Dec 23, 2025, noon UTC
        ))
    }

    func resetAccount(startingCash: Decimal) -> Single<AccountSummary> {
        resetRequests.append(startingCash)
        return Single.create { [weak self] observer in
            self?.pendingObserver = observer
            return Disposables.create()
        }
    }

    func succeed() {
        let amount = resetRequests.last ?? .zero
        let summary = AccountSummary(cash: amount, startingCash: amount, createdAt: Date())
        accountRelay.accept(summary)
        pendingObserver?(.success(summary))
    }

    func fail() {
        pendingObserver?(.failure(TradeError.persistenceFailed("disk full")))
    }
}

private final class SpyPracticeAccountRouter: PracticeAccountRouterProtocol {
    var confirmations: [(title: String, message: String, confirmTitle: String, onConfirm: () -> Void)] = []
    var finishes: [(toastTitle: String, toastMessage: String, announcement: String)] = []
    var dismissCount = 0
    var glossaryRequests: [(GlossaryKey, GlossaryExampleContext)] = []

    func presentConfirmation(title: String, message: String, confirmTitle: String, onConfirm: @escaping () -> Void) {
        confirmations.append((title, message, confirmTitle, onConfirm))
    }

    /// Called inside `finishReset`, so a test can see what state the sheet was in as it dismissed.
    var onFinishReset: (() -> Void)?

    func finishReset(toastTitle: String, toastMessage: String, announcement: String) {
        finishes.append((toastTitle, toastMessage, announcement))
        onFinishReset?()
    }

    func dismiss() {
        dismissCount += 1
    }

    func presentGlossary(_ term: GlossaryKey, context: GlossaryExampleContext) {
        glossaryRequests.append((term, context))
    }
}

final class PracticeAccountPresenterTests: XCTestCase {

    private var scheduler: TestScheduler!
    private var disposeBag: DisposeBag!

    override func setUp() {
        super.setUp()
        scheduler = TestScheduler(initialClock: 0)
        disposeBag = DisposeBag()
    }

    /// Runs `body` with Drivers delivering on the test scheduler, and returns every state drawn.
    private func run(
        interactor: FakePracticeAccountInteractor,
        router: SpyPracticeAccountRouter,
        _ body: (PracticeAccountPresenter) -> Void
    ) -> [PracticeAccountViewState] {
        var states: [PracticeAccountViewState] = []
        SharingScheduler.mock(scheduler: scheduler) {
            let presenter = PracticeAccountPresenter(interactor: interactor, router: router)
            let observer = scheduler.createObserver(PracticeAccountViewState.self)
            presenter.viewState.drive(observer).disposed(by: disposeBag)
            body(presenter)
            scheduler.start()
            states = observer.events.compactMap { $0.value.element }
        }
        return states
    }

    func testCurrentBalanceIsPreselectedAndCopyIsPinned() throws {
        let states = run(interactor: FakePracticeAccountInteractor(), router: SpyPracticeAccountRouter()) { _ in }
        let state = try XCTUnwrap(states.last)

        XCTAssertEqual(state.currentBalanceText, "$10,000.00")
        XCTAssertEqual(state.startedText, "Dec 23, 2025")
        XCTAssertEqual(state.options.map(\.title), ["$500", "$1,000", "$10,000", "$100,000"])
        XCTAssertEqual(state.options.map(\.accessibilityLabel), ["500 dollars", "1,000 dollars", "10,000 dollars", "100,000 dollars"])
        XCTAssertEqual(state.options.map(\.accessibilityIdentifier), [
            "practice_account_option_500", "practice_account_option_1000",
            "practice_account_option_10000", "practice_account_option_100000"
        ])
        XCTAssertEqual(state.options.map(\.isSelected), [false, false, true, false])
        XCTAssertEqual(state.selectedAmount, Decimal(10_000))
        XCTAssertTrue(state.isStartOverEnabled)
        XCTAssertFalse(state.isResetting)
        XCTAssertNil(state.errorTitle)
        XCTAssertNil(state.errorMessage)
        XCTAssertEqual(
            state.explanationText,
            "Starting over gives you a fresh practice account with $10,000. This erases your positions, order history, open limit orders and portfolio chart. Your watchlist and price alerts stay. You can't undo this."
        )
        XCTAssertEqual(state.startOverAccessibilityHint, "Asks you to confirm before starting over with $10,000.")

        XCTAssertEqual(PracticeAccountCopy.title, "Practice Account")
        XCTAssertEqual(PracticeAccountCopy.currentBalanceCaption, "Starting balance")
        XCTAssertEqual(PracticeAccountCopy.startedCaption, "Started")
        XCTAssertEqual(PracticeAccountCopy.pickerCaption, "New starting balance")
        XCTAssertEqual(PracticeAccountCopy.pickerHint, "Pick an amount close to what you'd really invest, so your trades feel real.")
        XCTAssertEqual(PracticeAccountCopy.explanationTitle, "What starting over does")
        XCTAssertEqual(PracticeAccountCopy.reassurance, "This is practice money, and starting over is a normal part of learning.")
        XCTAssertEqual(PracticeAccountCopy.holdTitle, "Hold to Start Over")
        XCTAssertEqual(PracticeAccountCopy.resettingTitle, "Starting Over…")
        XCTAssertEqual(PracticeAccountCopy.accessibleTitle, "Start Over")
        XCTAssertEqual(PracticeAccountCopy.cancelTitle, "Cancel")
    }

    func testCopyNamesWhatIsErasedAndKeptAndMakesNoRealMoneyClaims() {
        let text = [
            PracticeAccountCopy.explanation(amount: Decimal(500)),
            PracticeAccountCopy.explanation(amount: nil),
            PracticeAccountCopy.reassurance,
            PracticeAccountCopy.toastMessage(amount: Decimal(500))
        ].joined(separator: " ").lowercased()
        for erased in ["positions", "order history", "open limit orders", "portfolio chart"] {
            XCTAssertTrue(PracticeAccountCopy.erasedAndKept.contains(erased), erased)
        }
        for kept in ["watchlist", "price alerts"] {
            XCTAssertTrue(PracticeAccountCopy.erasedAndKept.contains(kept), kept)
        }
        // Accurate scope: the watchlist and alerts survive, so never say "everything". The rest
        // keep real-money banking out of a practice reset.
        XCTAssertEqual(
            CopyGuard.violations(in: text, alsoBanning: ["everything", "all your data", "real money", "withdraw", "deposit"]),
            [],
            text
        )
        XCTAssertTrue(text.contains("practice"))
        XCTAssertTrue(PracticeAccountCopy.erasedAndKept.hasSuffix("You can't undo this."), "Say it's permanent")
    }

    func testNonPresetBalanceSelectsNothingAndDisablesStartOverUntilPicked() throws {
        let interactor = FakePracticeAccountInteractor(startingCash: Decimal(2_500))
        let states = run(interactor: interactor, router: SpyPracticeAccountRouter()) { presenter in
            scheduler.scheduleAt(10) { presenter.didConfirmHold() }
            scheduler.scheduleAt(20) { presenter.didSelect(amount: Decimal(500)) }
        }
        let initial = try XCTUnwrap(states.first)
        XCTAssertEqual(initial.currentBalanceText, "$2,500.00")
        XCTAssertEqual(initial.options.filter(\.isSelected).count, 0)
        XCTAssertNil(initial.selectedAmount)
        XCTAssertFalse(initial.isStartOverEnabled)
        XCTAssertEqual(
            initial.explanationText,
            "Choose a starting balance above. This erases your positions, order history, open limit orders and portfolio chart. Your watchlist and price alerts stay. You can't undo this."
        )
        XCTAssertEqual(initial.startOverAccessibilityHint, "Choose a starting balance first.")
        XCTAssertTrue(interactor.resetRequests.isEmpty, "A disabled Start over does nothing")

        let picked = try XCTUnwrap(states.last)
        XCTAssertEqual(picked.selectedAmount, Decimal(500))
        XCTAssertEqual(picked.options.map(\.isSelected), [true, false, false, false])
        XCTAssertTrue(picked.isStartOverEnabled)
        XCTAssertTrue(picked.explanationText.hasPrefix("Starting over gives you a fresh practice account with $500."))
    }

    func testHoldStartsOverWithThePickedAmountAndFinishesWithToastAndAnnouncement() throws {
        let interactor = FakePracticeAccountInteractor()
        let router = SpyPracticeAccountRouter()
        let states = run(interactor: interactor, router: router) { presenter in
            scheduler.scheduleAt(10) { presenter.didSelect(amount: Decimal(1_000)) }
            scheduler.scheduleAt(20) { presenter.didConfirmHold() }
            // A second hold, a new pick or Cancel while the reset runs are all ignored.
            scheduler.scheduleAt(25) {
                presenter.didConfirmHold()
                presenter.didSelect(amount: Decimal(500))
                presenter.didTapCancel()
            }
            scheduler.scheduleAt(30) { interactor.succeed() }
        }

        XCTAssertEqual(interactor.resetRequests, [Decimal(1_000)])
        XCTAssertEqual(router.dismissCount, 0)
        let resetting = try XCTUnwrap(states.first { $0.isResetting })
        XCTAssertFalse(resetting.isStartOverEnabled)
        XCTAssertEqual(resetting.selectedAmount, Decimal(1_000))

        XCTAssertEqual(router.finishes.count, 1)
        XCTAssertEqual(router.finishes[0].toastTitle, "Fresh Start")
        XCTAssertEqual(router.finishes[0].toastMessage, "Your $1,000 practice account is ready.")
        XCTAssertEqual(router.finishes[0].announcement, "Fresh Start. Your $1,000 practice account is ready.")

        let final = try XCTUnwrap(states.last)
        XCTAssertTrue(final.isResetting, "Stays resetting while the sheet dismisses")
        XCTAssertFalse(final.isStartOverEnabled)
        XCTAssertEqual(final.currentBalanceText, "$1,000.00")
        XCTAssertNil(final.errorTitle)
    }

    func testSuccessfulResetKeepsResettingStateThroughTheDismissal() throws {
        let interactor = FakePracticeAccountInteractor()
        let router = SpyPracticeAccountRouter()
        var observer: TestableObserver<PracticeAccountViewState>!
        var finishedAt: TestTime?
        router.onFinishReset = { finishedAt = self.scheduler.clock }
        SharingScheduler.mock(scheduler: scheduler) {
            let presenter = PracticeAccountPresenter(interactor: interactor, router: router)
            observer = scheduler.createObserver(PracticeAccountViewState.self)
            presenter.viewState.drive(observer).disposed(by: disposeBag)
            scheduler.scheduleAt(10) { presenter.didSelect(amount: Decimal(500)) }
            scheduler.scheduleAt(20) { presenter.didConfirmHold() }
            scheduler.scheduleAt(30) { interactor.succeed() }
            scheduler.scheduleAt(40) { presenter.didConfirmHold() } // a press during the dismissal
            scheduler.start()
        }

        // Each Driver hop delivers on the test scheduler one virtual tick after the action that caused it.
        let finishTime = try XCTUnwrap(finishedAt)
        XCTAssertEqual(finishTime, 31, "finishReset runs on the Driver tick right after the success at 30")
        let startedResetting = try XCTUnwrap(observer.events.first { $0.value.element?.isResetting == true }?.time)
        XCTAssertEqual(startedResetting, 21, "Resetting is drawn on the tick after the hold at 20")
        // Nothing drawn from the hold onwards may show "Hold to Start Over" or an enabled button again.
        let afterHold = observer.events.filter { $0.time >= startedResetting }.compactMap { $0.value.element }
        XCTAssertFalse(afterHold.isEmpty)
        XCTAssertTrue(afterHold.allSatisfy(\.isResetting))
        XCTAssertTrue(afterHold.allSatisfy { !$0.isStartOverEnabled })
        XCTAssertEqual(afterHold.last?.currentBalanceText, "$500.00")
        XCTAssertEqual(interactor.resetRequests, [Decimal(500)], "A press during the dismissal is ignored")
        XCTAssertEqual(router.finishes.count, 1)
    }

    func testFailedResetShowsInlineErrorAndCanBeRetried() throws {
        let interactor = FakePracticeAccountInteractor()
        let router = SpyPracticeAccountRouter()
        var failedState: PracticeAccountViewState?
        let states = run(interactor: interactor, router: router) { presenter in
            scheduler.scheduleAt(10) { presenter.didSelect(amount: Decimal(500)) }
            scheduler.scheduleAt(20) { presenter.didConfirmHold() }
            scheduler.scheduleAt(30) { interactor.fail() }
            scheduler.scheduleAt(40) { presenter.didConfirmHold() }
            scheduler.scheduleAt(50) { interactor.succeed() }
        }
        failedState = states.first { $0.errorTitle != nil }

        let failed = try XCTUnwrap(failedState)
        XCTAssertEqual(failed.errorTitle, "Couldn't start over")
        XCTAssertEqual(failed.errorMessage, "Your account wasn't changed. Please try again.")
        XCTAssertFalse(failed.isResetting)
        XCTAssertTrue(failed.isStartOverEnabled, "The user can try again")
        XCTAssertEqual(failed.currentBalanceText, "$10,000.00", "Nothing changed")
        XCTAssertEqual(failed.selectedAmount, Decimal(500), "The pick is kept for the retry")

        XCTAssertEqual(interactor.resetRequests, [Decimal(500), Decimal(500)])
        XCTAssertEqual(router.finishes.count, 1, "Only the retry finishes")
        XCTAssertNil(states.last?.errorTitle, "Retrying clears the error")
    }

    func testAccessibleConfirmationAsksFirstAndOnlyStartsOverOnConfirm() {
        let interactor = FakePracticeAccountInteractor()
        let router = SpyPracticeAccountRouter()
        var requestsBeforeConfirm: [Decimal]?
        _ = run(interactor: interactor, router: router) { presenter in
            scheduler.scheduleAt(10) { presenter.didSelect(amount: Decimal(1_000)) }
            scheduler.scheduleAt(20) { presenter.didRequestAccessibleConfirmation() }
            scheduler.scheduleAt(30) {
                requestsBeforeConfirm = interactor.resetRequests
                router.confirmations.first?.onConfirm()
            }
        }

        XCTAssertEqual(router.confirmations.count, 1)
        XCTAssertEqual(router.confirmations[0].title, "Start over with $1,000?")
        XCTAssertEqual(
            router.confirmations[0].message,
            "This erases your positions, order history, open limit orders and portfolio chart. Your watchlist and price alerts stay. You can't undo this."
        )
        XCTAssertEqual(router.confirmations[0].confirmTitle, "Start Over")
        XCTAssertEqual(requestsBeforeConfirm, [], "Nothing happens until the user confirms")
        XCTAssertEqual(interactor.resetRequests, [Decimal(1_000)])
    }

    func testCancelDismissesAndInfoUsesTheCurrentStartingBalance() {
        let router = SpyPracticeAccountRouter()
        _ = run(interactor: FakePracticeAccountInteractor(), router: router) { presenter in
            scheduler.scheduleAt(10) { presenter.didTapInfo(.startingBalance) }
            scheduler.scheduleAt(20) { presenter.didTapCancel() }
        }
        XCTAssertEqual(router.dismissCount, 1)
        XCTAssertEqual(router.glossaryRequests.map(\.0), [.startingBalance])
        XCTAssertEqual(router.glossaryRequests.first?.1.startingCash, Decimal(10_000))
        XCTAssertTrue(router.finishes.isEmpty)
    }

    func testOnlyPresetAmountsCanBePicked() throws {
        let states = run(interactor: FakePracticeAccountInteractor(), router: SpyPracticeAccountRouter()) { presenter in
            scheduler.scheduleAt(10) { presenter.didSelect(amount: Decimal(1_234)) }
        }
        XCTAssertEqual(states.last?.selectedAmount, Decimal(10_000))
        XCTAssertEqual(PracticeAccountPresenter.presets, [500, 1_000, 10_000, 100_000])
    }
}
