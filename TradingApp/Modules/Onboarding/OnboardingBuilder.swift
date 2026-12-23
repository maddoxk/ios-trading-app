import UIKit

enum OnboardingBuilder {

    /// The welcome, ready to present full screen, or nil when the user has already seen it.
    static func buildIfNeeded(dependencies: AppDependencies) -> UIViewController? {
        buildIfNeeded(repository: dependencies.portfolioRepository, preferences: dependencies.onboardingPreferences)
    }

    static func buildIfNeeded(
        repository: PortfolioRepositoryProtocol,
        preferences: OnboardingPreferencesProtocol
    ) -> UIViewController? {
        guard !preferences.hasCompletedWelcome else { return nil }
        return build(repository: repository, preferences: preferences)
    }

    static func build(
        repository: PortfolioRepositoryProtocol,
        preferences: OnboardingPreferencesProtocol
    ) -> UIViewController {
        let interactor = OnboardingInteractor(repository: repository, preferences: preferences)
        let router = OnboardingRouter()
        let presenter = OnboardingPresenter(interactor: interactor, router: router)
        let viewController = OnboardingViewController(presenter: presenter)
        presenter.view = viewController
        router.viewController = viewController

        viewController.modalPresentationStyle = .fullScreen
        viewController.modalTransitionStyle = .crossDissolve
        return viewController
    }
}
