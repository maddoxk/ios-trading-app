@testable import TradingApp

final class FakeOnboardingPreferences: OnboardingPreferencesProtocol {
    var hasCompletedWelcome: Bool
    private(set) var markCount = 0

    init(hasCompletedWelcome: Bool = false) {
        self.hasCompletedWelcome = hasCompletedWelcome
    }

    func markWelcomeCompleted() {
        markCount += 1
        hasCompletedWelcome = true
    }
}
