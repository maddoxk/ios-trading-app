import XCTest
@testable import TradingApp

final class OnboardingPreferencesTests: XCTestCase {

    private var suiteName: String!
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        suiteName = "OnboardingPreferencesTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        super.tearDown()
    }

    func testDefaultsToNotSeen() {
        let preferences = OnboardingPreferences(defaults: defaults, launchArguments: [])
        XCTAssertFalse(preferences.hasCompletedWelcome)
    }

    func testMarkCompletedPersistsAcrossInstances() {
        OnboardingPreferences(defaults: defaults, launchArguments: []).markWelcomeCompleted()

        // A new instance on the same defaults stands in for a relaunch.
        let relaunched = OnboardingPreferences(defaults: defaults, launchArguments: [])
        XCTAssertTrue(relaunched.hasCompletedWelcome)
        XCTAssertTrue(defaults.bool(forKey: OnboardingPreferences.welcomeCompletedKey))
    }

    func testSkipArgumentReportsSeenWithoutWritingAnything() {
        let preferences = OnboardingPreferences(defaults: defaults, launchArguments: ["-inMemoryPersistence", "-skipOnboarding"])
        XCTAssertTrue(preferences.hasCompletedWelcome)
        XCTAssertNil(defaults.object(forKey: OnboardingPreferences.welcomeCompletedKey))
        XCTAssertFalse(OnboardingPreferences(defaults: defaults, launchArguments: []).hasCompletedWelcome)
    }

    func testResetArgumentClearsTheSavedFlag() {
        defaults.set(true, forKey: OnboardingPreferences.welcomeCompletedKey)
        let preferences = OnboardingPreferences(defaults: defaults, launchArguments: ["-resetOnboarding"])
        XCTAssertFalse(preferences.hasCompletedWelcome)

        preferences.markWelcomeCompleted()
        XCTAssertTrue(preferences.hasCompletedWelcome)
    }

    func testArgumentNamesArePinned() {
        XCTAssertEqual(OnboardingPreferences.skipArgument, "-skipOnboarding")
        XCTAssertEqual(OnboardingPreferences.resetArgument, "-resetOnboarding")
    }
}
