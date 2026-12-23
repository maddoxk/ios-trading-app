import Foundation

/// Remembers whether the user has finished (or skipped) the first-run welcome.
protocol OnboardingPreferencesProtocol: AnyObject {
    var hasCompletedWelcome: Bool { get }
    func markWelcomeCompleted()
}

/// `UserDefaults`-backed welcome preference. The defaults and launch arguments are injected so
/// tests can use a throwaway suite and simulate `-skipOnboarding` / `-resetOnboarding`.
final class OnboardingPreferences: OnboardingPreferencesProtocol {

    static let welcomeCompletedKey = "onboarding.welcomeCompleted"
    /// Reports the welcome as already seen, without writing anything. Used by UI tests.
    static let skipArgument = "-skipOnboarding"
    /// Clears the saved flag at launch so the welcome shows again. Used by UI tests.
    static let resetArgument = "-resetOnboarding"

    private let defaults: UserDefaults
    private let skipsWelcome: Bool

    init(
        defaults: UserDefaults = .standard,
        launchArguments: [String] = ProcessInfo.processInfo.arguments
    ) {
        self.defaults = defaults
        self.skipsWelcome = launchArguments.contains(Self.skipArgument)
        if launchArguments.contains(Self.resetArgument) {
            defaults.removeObject(forKey: Self.welcomeCompletedKey)
        }
    }

    var hasCompletedWelcome: Bool {
        skipsWelcome || defaults.bool(forKey: Self.welcomeCompletedKey)
    }

    func markWelcomeCompleted() {
        defaults.set(true, forKey: Self.welcomeCompletedKey)
    }
}
