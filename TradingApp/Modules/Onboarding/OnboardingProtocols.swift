import Foundation
import RxCocoa
import RxSwift

/// One numbered step on the "How a trade works" page.
struct OnboardingStepViewModel: Equatable {
    /// e.g. "1".
    let number: String
    let text: String
    /// e.g. "Step 1 of 4. Tap a stock in your Watchlist."
    let accessibilityLabel: String
}

struct OnboardingPageViewModel: Equatable {
    /// Decorative SF Symbol shown above the title.
    let symbolName: String
    let title: String
    /// Spoken title, for titles with glyphs VoiceOver would read oddly (like ⓘ).
    let titleAccessibilityLabel: String
    let body: String
    let bodyAccessibilityLabel: String
    /// Secondary line under the body (page 1 only). Nil when there is none.
    let note: String?
    let steps: [OnboardingStepViewModel]
    /// e.g. "onboarding_page_0".
    let accessibilityIdentifier: String
}

struct OnboardingViewState: Equatable {
    let pages: [OnboardingPageViewModel]
    let currentPage: Int
    /// "Next" on every page but the last, which shows "Start Practicing".
    let primaryTitle: String
    let primaryAccessibilityIdentifier: String
    /// "Page 1 of 3", read by VoiceOver on the page control.
    let pageAccessibilityValue: String

    var isLastPage: Bool { currentPage == pages.count - 1 }
}

protocol OnboardingViewProtocol: AnyObject {}

protocol OnboardingInteractorProtocol: AnyObject {
    /// The account's starting cash, so page 1 stays right after the account is started over.
    var startingCash: Observable<Decimal> { get }
    func markWelcomeCompleted()
}

protocol OnboardingPresenterProtocol: AnyObject {
    var viewState: Driver<OnboardingViewState> { get }

    /// Next on pages 1 and 2, or Start Practicing on the last page.
    func didTapPrimary()
    func didTapSkip()
    /// `index` is now on screen: the user swiped or used the page control there, or a Next
    /// transition finished. Next is ignored between a Next tap and this confirmation.
    func didShowPage(_ index: Int)
}

protocol OnboardingRouterProtocol: AnyObject {
    /// Dismisses the welcome, revealing the Watchlist underneath.
    func dismiss()
}
