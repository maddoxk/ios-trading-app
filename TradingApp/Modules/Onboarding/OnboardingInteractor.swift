import Foundation
import RxSwift

final class OnboardingInteractor: OnboardingInteractorProtocol {

    private let repository: PortfolioRepositoryProtocol
    private let preferences: OnboardingPreferencesProtocol

    init(repository: PortfolioRepositoryProtocol, preferences: OnboardingPreferencesProtocol) {
        self.repository = repository
        self.preferences = preferences
    }

    var startingCash: Observable<Decimal> {
        repository.account
            .map(\.startingCash)
            .distinctUntilChanged()
    }

    func markWelcomeCompleted() {
        preferences.markWelcomeCompleted()
    }
}
