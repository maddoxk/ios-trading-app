import Foundation
import RxCocoa
import RxRelay
import RxSwift

/// All user-facing copy for the welcome, in one place so tests can pin it (and for later localization).
/// Keep it factual: no recommendations, no promises about returns.
enum OnboardingCopy {
    static let skipTitle = "Skip"
    static let skipHint = "Closes the welcome and opens your Watchlist."
    static let nextTitle = "Next"
    static let startTitle = "Start Practicing"

    static let practiceTitle = "Practice with pretend money"
    static func practiceBody(startingCash: Decimal) -> String {
        "You have \(Formatters.currency(startingCash)) of practice cash. It's not real money, so nothing real is at stake."
    }
    static let practiceNote = "Prices are simulated, not live market data. They move on their own and won't match real stock prices."

    static let tradeTitle = "How a trade works"
    static let tradeBody = "Buying a stock takes four steps:"
    static let tradeSteps = [
        "Tap a stock in your Watchlist.",
        "On the stock's page, tap Buy, for example \u{201C}Buy AAPL\u{201D}.",
        "Choose how many shares with the keypad.",
        "Press and hold the button until it fills. If you let go early, nothing is bought."
    ]

    static let infoTitle = "Stuck on a word? Tap \u{24D8}"
    static let infoTitleSpoken = "Stuck on a word? Tap the info button."
    static let infoBody = "Look for \u{24D8} next to terms like \u{201C}buying power\u{201D}. Tap it for a short explanation in plain language."
    static let infoBodySpoken = "Look for the info button next to terms like \u{201C}buying power\u{201D}. Tap it for a short explanation in plain language."

    static func pageValue(_ index: Int, of count: Int) -> String {
        "Page \(index + 1) of \(count)"
    }

    static func stepLabel(_ index: Int, of count: Int, text: String) -> String {
        "Step \(index + 1) of \(count). \(text)"
    }
}

final class OnboardingPresenter: OnboardingPresenterProtocol {

    static let pageCount = 3

    weak var view: OnboardingViewProtocol?
    private let interactor: OnboardingInteractorProtocol
    private let router: OnboardingRouterProtocol

    private let currentPageRelay = BehaviorRelay<Int>(value: 0)
    /// Skip and Start can both land in the same run loop (or be double-tapped); finish only once.
    private var didFinish = false
    /// True from a Next tap until the view reports the new page is on screen. A quick double tap
    /// on page 2 would otherwise land on "Start Practicing" before page 3 was ever seen.
    private var isChangingPage = false

    init(interactor: OnboardingInteractorProtocol, router: OnboardingRouterProtocol) {
        self.interactor = interactor
        self.router = router
    }

    lazy var viewState: Driver<OnboardingViewState> = {
        Driver.combineLatest(
            interactor.startingCash.asDriver(onErrorDriveWith: .empty()),
            currentPageRelay.asDriver().distinctUntilChanged()
        )
        .map { startingCash, page in
            Self.makeState(startingCash: startingCash, currentPage: page)
        }
        .distinctUntilChanged()
    }()

    func didTapPrimary() {
        guard !isChangingPage else { return }
        let page = currentPageRelay.value
        if page < Self.pageCount - 1 {
            isChangingPage = true
            currentPageRelay.accept(page + 1)
        } else {
            finish()
        }
    }

    func didTapSkip() {
        finish()
    }

    func didShowPage(_ index: Int) {
        isChangingPage = false
        currentPageRelay.accept(min(max(index, 0), Self.pageCount - 1))
    }

    private func finish() {
        guard !didFinish else { return }
        didFinish = true
        interactor.markWelcomeCompleted()
        router.dismiss()
    }

    // MARK: - State

    static func makeState(startingCash: Decimal, currentPage: Int) -> OnboardingViewState {
        let pages = makePages(startingCash: startingCash)
        let isLast = currentPage == pages.count - 1
        return OnboardingViewState(
            pages: pages,
            currentPage: currentPage,
            primaryTitle: isLast ? OnboardingCopy.startTitle : OnboardingCopy.nextTitle,
            primaryAccessibilityIdentifier: isLast ? "onboarding_start" : "onboarding_next",
            pageAccessibilityValue: OnboardingCopy.pageValue(currentPage, of: pages.count)
        )
    }

    static func makePages(startingCash: Decimal) -> [OnboardingPageViewModel] {
        let practiceBody = OnboardingCopy.practiceBody(startingCash: startingCash)
        let steps = OnboardingCopy.tradeSteps.enumerated().map { index, text in
            OnboardingStepViewModel(
                number: "\(index + 1)",
                text: text,
                accessibilityLabel: OnboardingCopy.stepLabel(index, of: OnboardingCopy.tradeSteps.count, text: text)
            )
        }
        return [
            OnboardingPageViewModel(
                symbolName: "banknote",
                title: OnboardingCopy.practiceTitle,
                titleAccessibilityLabel: OnboardingCopy.practiceTitle,
                body: practiceBody,
                bodyAccessibilityLabel: practiceBody,
                note: OnboardingCopy.practiceNote,
                steps: [],
                accessibilityIdentifier: "onboarding_page_0"
            ),
            OnboardingPageViewModel(
                symbolName: "hand.tap",
                title: OnboardingCopy.tradeTitle,
                titleAccessibilityLabel: OnboardingCopy.tradeTitle,
                body: OnboardingCopy.tradeBody,
                bodyAccessibilityLabel: OnboardingCopy.tradeBody,
                note: nil,
                steps: steps,
                accessibilityIdentifier: "onboarding_page_1"
            ),
            OnboardingPageViewModel(
                symbolName: "info.circle",
                title: OnboardingCopy.infoTitle,
                titleAccessibilityLabel: OnboardingCopy.infoTitleSpoken,
                body: OnboardingCopy.infoBody,
                bodyAccessibilityLabel: OnboardingCopy.infoBodySpoken,
                note: nil,
                steps: [],
                accessibilityIdentifier: "onboarding_page_2"
            )
        ]
    }
}
