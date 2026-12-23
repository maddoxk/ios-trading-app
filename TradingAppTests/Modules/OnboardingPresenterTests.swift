import XCTest
import RxCocoa
import RxRelay
import RxSwift
import RxTest
@testable import TradingApp

private final class FakeOnboardingInteractor: OnboardingInteractorProtocol {
    let startingCashRelay: BehaviorRelay<Decimal>
    var startingCash: Observable<Decimal> { startingCashRelay.asObservable() }
    private(set) var markCount = 0

    init(startingCash: Decimal = Decimal(10_000)) {
        startingCashRelay = BehaviorRelay(value: startingCash)
    }

    func markWelcomeCompleted() {
        markCount += 1
    }
}

private final class SpyOnboardingRouter: OnboardingRouterProtocol {
    private(set) var dismissCount = 0

    func dismiss() {
        dismissCount += 1
    }
}

final class OnboardingPresenterTests: XCTestCase {

    private var scheduler: TestScheduler!
    private var disposeBag: DisposeBag!

    override func setUp() {
        super.setUp()
        scheduler = TestScheduler(initialClock: 0)
        disposeBag = DisposeBag()
    }

    /// Runs `body` at virtual time 10 with Drivers on the test scheduler, and returns every state drawn.
    private func run(
        interactor: FakeOnboardingInteractor,
        router: SpyOnboardingRouter,
        _ body: @escaping (OnboardingPresenter) -> Void = { _ in }
    ) -> [OnboardingViewState] {
        var states: [OnboardingViewState] = []
        SharingScheduler.mock(scheduler: scheduler) {
            let presenter = OnboardingPresenter(interactor: interactor, router: router)
            let observer = scheduler.createObserver(OnboardingViewState.self)
            presenter.viewState.drive(observer).disposed(by: disposeBag)
            scheduler.scheduleAt(10) { body(presenter) }
            scheduler.start()
            states = observer.events.compactMap { $0.value.element }
        }
        return states
    }

    // MARK: - Copy

    func testFirstPageShowsTheAccountsStartingCashAndPinsAllCopy() throws {
        let states = run(interactor: FakeOnboardingInteractor(), router: SpyOnboardingRouter())
        let state = try XCTUnwrap(states.last)

        XCTAssertEqual(state.currentPage, 0)
        XCTAssertEqual(state.pages.count, 3)
        XCTAssertEqual(state.primaryTitle, "Next")
        XCTAssertEqual(state.primaryAccessibilityIdentifier, "onboarding_next")
        XCTAssertEqual(state.pageAccessibilityValue, "Page 1 of 3")
        XCTAssertFalse(state.isLastPage)

        let practice = state.pages[0]
        XCTAssertEqual(practice.title, "Practice with pretend money")
        XCTAssertEqual(practice.body, "You have $10,000.00 of practice cash. It's not real money, so nothing real is at stake.")
        XCTAssertEqual(practice.note, "Prices are simulated, not live market data. They move on their own and won't match real stock prices.")
        XCTAssertEqual(practice.symbolName, "banknote")
        XCTAssertEqual(practice.accessibilityIdentifier, "onboarding_page_0")
        XCTAssertTrue(practice.steps.isEmpty)

        let trade = state.pages[1]
        XCTAssertEqual(trade.title, "How a trade works")
        XCTAssertEqual(trade.body, "Buying a stock takes four steps:")
        XCTAssertNil(trade.note)
        XCTAssertEqual(trade.steps.map(\.number), ["1", "2", "3", "4"])
        XCTAssertEqual(trade.steps.map(\.text), [
            "Tap a stock in your Watchlist.",
            "On the stock's page, tap Buy, for example \u{201C}Buy AAPL\u{201D}.",
            "Choose how many shares with the keypad.",
            "Press and hold the button until it fills. If you let go early, nothing is bought."
        ])
        XCTAssertEqual(trade.steps[0].accessibilityLabel, "Step 1 of 4. Tap a stock in your Watchlist.")
        XCTAssertEqual(trade.steps[3].accessibilityLabel, "Step 4 of 4. Press and hold the button until it fills. If you let go early, nothing is bought.")

        let info = state.pages[2]
        XCTAssertEqual(info.title, "Stuck on a word? Tap \u{24D8}")
        XCTAssertEqual(info.titleAccessibilityLabel, "Stuck on a word? Tap the info button.")
        XCTAssertEqual(info.body, "Look for \u{24D8} next to terms like \u{201C}buying power\u{201D}. Tap it for a short explanation in plain language.")
        XCTAssertEqual(info.bodyAccessibilityLabel, "Look for the info button next to terms like \u{201C}buying power\u{201D}. Tap it for a short explanation in plain language.")
        XCTAssertEqual(info.symbolName, "info.circle", "Same glyph as AppInfoButton")

        XCTAssertEqual(OnboardingCopy.skipTitle, "Skip")
        XCTAssertEqual(OnboardingCopy.skipHint, "Closes the welcome and opens your Watchlist.")
        XCTAssertEqual(OnboardingCopy.nextTitle, "Next")
        XCTAssertEqual(OnboardingCopy.startTitle, "Start Practicing")
    }

    func testStartingCashIsFormattedFromTheAccountAndUpdatesAfterAReset() throws {
        let interactor = FakeOnboardingInteractor(startingCash: Decimal(string: "1234.5")!)
        let states = run(interactor: interactor, router: SpyOnboardingRouter()) { _ in
            interactor.startingCashRelay.accept(Decimal(500))
        }
        XCTAssertEqual(states.first?.pages[0].body, "You have $1,234.50 of practice cash. It's not real money, so nothing real is at stake.")
        XCTAssertEqual(states.last?.pages[0].body, "You have $500.00 of practice cash. It's not real money, so nothing real is at stake.")
        XCTAssertEqual(states.last?.pages[0].bodyAccessibilityLabel, states.last?.pages[0].body)
    }

    func testCopyGivesNoAdviceAndPromisesNoReturns() {
        let pages = OnboardingPresenter.makePages(startingCash: Decimal(10_000))
        // Both what's shown and what VoiceOver says.
        let text = (pages.flatMap { page in
            [page.title, page.titleAccessibilityLabel, page.body, page.bodyAccessibilityLabel, page.note ?? ""]
                + page.steps.map(\.text) + page.steps.map(\.accessibilityLabel)
        }
            + [OnboardingCopy.skipTitle, OnboardingCopy.nextTitle, OnboardingCopy.startTitle, OnboardingCopy.skipHint])
            .joined(separator: " ")
            .lowercased()
        // The shared guard covers advice, promises and "best"/"safe" claims. "earn" is this
        // screen's own extra, matched anywhere so "earned" and "earnings" are caught too.
        XCTAssertEqual(CopyGuard.violations(in: text, alsoBanning: ["earn"]), [], text)
        XCTAssertTrue(text.contains("practice cash"))
        XCTAssertTrue(text.contains("not real money"))
        XCTAssertTrue(text.contains("simulated, not live market data"))
    }

    // MARK: - Paging

    func testNextWalksThroughThePagesAndTheLastPageOffersStart() throws {
        let router = SpyOnboardingRouter()
        let interactor = FakeOnboardingInteractor()
        let states = run(interactor: interactor, router: router) { presenter in
            presenter.didTapPrimary()
            presenter.didShowPage(1)
            presenter.didTapPrimary()
            presenter.didShowPage(2)
        }

        XCTAssertEqual(states.map(\.currentPage), [0, 1, 2])
        XCTAssertEqual(states.map(\.pageAccessibilityValue), ["Page 1 of 3", "Page 2 of 3", "Page 3 of 3"])
        XCTAssertEqual(states.map(\.primaryTitle), ["Next", "Next", "Start Practicing"])
        XCTAssertEqual(states.map(\.primaryAccessibilityIdentifier), ["onboarding_next", "onboarding_next", "onboarding_start"])
        XCTAssertTrue(try XCTUnwrap(states.last).isLastPage)
        XCTAssertEqual(interactor.markCount, 0, "Paging alone doesn't finish the welcome")
        XCTAssertEqual(router.dismissCount, 0)
    }

    func testSwipedPagesAreClampedAndRepeatsAreIgnored() {
        let states = run(interactor: FakeOnboardingInteractor(), router: SpyOnboardingRouter()) { presenter in
            presenter.didShowPage(2)
            presenter.didShowPage(2)
            presenter.didShowPage(7)
            presenter.didShowPage(-1)
        }
        XCTAssertEqual(states.map(\.currentPage), [0, 2, 0])
    }

    func testRapidSecondNextOnPageTwoIsIgnoredUntilPageThreeIsShown() {
        let router = SpyOnboardingRouter()
        let interactor = FakeOnboardingInteractor()
        var dismissesBeforePageThreeShown = -1
        let states = run(interactor: interactor, router: router) { presenter in
            presenter.didTapPrimary()
            presenter.didShowPage(1)
            // Double tap on page 2: the second tap would land on "Start Practicing".
            presenter.didTapPrimary()
            presenter.didTapPrimary()
            presenter.didTapPrimary()
            dismissesBeforePageThreeShown = router.dismissCount
            // Once page 3 is on screen, Start Practicing works.
            presenter.didShowPage(2)
            presenter.didTapPrimary()
        }
        XCTAssertEqual(dismissesBeforePageThreeShown, 0, "Taps during the page change must not finish")
        XCTAssertEqual(states.map(\.currentPage), [0, 1, 2])
        XCTAssertEqual(interactor.markCount, 1)
        XCTAssertEqual(router.dismissCount, 1)
    }

    func testSkipStillWorksWhileAPageChangeIsInProgress() {
        let router = SpyOnboardingRouter()
        let interactor = FakeOnboardingInteractor()
        _ = run(interactor: interactor, router: router) { presenter in
            presenter.didTapPrimary()
            presenter.didTapSkip()
        }
        XCTAssertEqual(interactor.markCount, 1)
        XCTAssertEqual(router.dismissCount, 1)
    }

    func testASwipeAlsoEndsTheNextGuard() {
        let states = run(interactor: FakeOnboardingInteractor(), router: SpyOnboardingRouter()) { presenter in
            presenter.didTapPrimary()
            presenter.didTapPrimary() // ignored: page 2 isn't on screen yet
            presenter.didShowPage(0) // the user grabbed the pager and swiped back
            presenter.didTapPrimary()
        }
        XCTAssertEqual(states.map(\.currentPage), [0, 1, 0, 1])
    }

    // MARK: - Finishing

    func testStartOnTheLastPageMarksSeenAndDismissesOnce() {
        let router = SpyOnboardingRouter()
        let interactor = FakeOnboardingInteractor()
        _ = run(interactor: interactor, router: router) { presenter in
            presenter.didTapPrimary()
            presenter.didShowPage(1)
            presenter.didTapPrimary()
            presenter.didShowPage(2)
            presenter.didTapPrimary()
            // A double tap, or Skip landing in the same moment, must not finish twice.
            presenter.didTapPrimary()
            presenter.didTapSkip()
        }
        XCTAssertEqual(interactor.markCount, 1)
        XCTAssertEqual(router.dismissCount, 1)
    }

    func testSkipFromAnyPageMarksSeenAndDismisses() {
        for page in 0..<OnboardingPresenter.pageCount {
            let router = SpyOnboardingRouter()
            let interactor = FakeOnboardingInteractor()
            _ = run(interactor: interactor, router: router) { presenter in
                presenter.didShowPage(page)
                presenter.didTapSkip()
            }
            XCTAssertEqual(interactor.markCount, 1, "page \(page)")
            XCTAssertEqual(router.dismissCount, 1, "page \(page)")
            scheduler = TestScheduler(initialClock: 0)
        }
    }

    func testPresenterDoesNotRetainItself() {
        weak var weakPresenter: OnboardingPresenter?
        autoreleasepool {
            let presenter = OnboardingPresenter(interactor: FakeOnboardingInteractor(), router: SpyOnboardingRouter())
            let bag = DisposeBag()
            presenter.viewState.drive().disposed(by: bag)
            presenter.didTapPrimary()
            weakPresenter = presenter
        }
        XCTAssertNil(weakPresenter)
    }
}
