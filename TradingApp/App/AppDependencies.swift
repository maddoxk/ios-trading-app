import CoreData
import Foundation

/// Composition root container holding shared app-wide services injected into VIPER builders.
/// No singletons: created once in `SceneDelegate` and passed explicitly to every module builder.
struct AppDependencies {
    let marketSimulator: MarketSimulatorProtocol
    let portfolioRepository: PortfolioRepositoryProtocol
    let limitOrderMatcher: LimitOrderMatcherProtocol
    let priceAlertMonitor: PriceAlertMonitorProtocol
    let notificationDeliverer: AlertNotificationDelivering
    let onboardingPreferences: OnboardingPreferencesProtocol

    /// The result of opening the practice account at launch.
    enum LaunchState {
        case ready(AppDependencies)
        /// The store didn't open. Nothing that reads or writes it has been built or started.
        case storeUnavailable(StoreRecovery)
    }

    /// Opens the store, and builds the app only once it has opened.
    static func launch(recovery: StoreRecovery = storeRecovery()) -> LaunchState {
        switch recovery.open() {
        case .success(let persistence):
            return .ready(live(persistence: persistence))
        case .failure:
            return .storeUnavailable(recovery)
        }
    }

    /// `-inMemoryPersistence` keeps nothing between launches. `-simulateStoreLoadFailure` (debug
    /// builds only) fails the first open of a throwaway store, so UI tests can reach the recovery
    /// screen without touching the real practice account.
    static func storeRecovery(arguments: [String] = ProcessInfo.processInfo.arguments) -> StoreRecovery {
        #if DEBUG
        if arguments.contains("-simulateStoreLoadFailure") {
            let temporary = FileManager.default.temporaryDirectory
            // Clear the throwaway stores of earlier launches. Only these folders, nothing else.
            let earlier = (try? FileManager.default.contentsOfDirectory(at: temporary, includingPropertiesForKeys: nil)) ?? []
            for folder in earlier where folder.lastPathComponent.hasPrefix(simulatedFailureFolderPrefix) {
                try? FileManager.default.removeItem(at: folder)
            }
            let directory = temporary.appendingPathComponent(simulatedFailureFolderPrefix + UUID().uuidString)
            try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            var shouldFail = true
            return StoreRecovery(storeURL: directory.appendingPathComponent("Model.sqlite")) { container in
                guard shouldFail else { return PersistenceController.defaultLoader(container) }
                shouldFail = false
                return NSError(domain: NSCocoaErrorDomain, code: NSPersistentStoreOpenError)
            }
        }
        #endif
        let inMemory = arguments.contains("-inMemoryPersistence")
        return StoreRecovery(storeURL: inMemory ? URL(fileURLWithPath: "/dev/null") : PersistenceController.defaultStoreURL)
    }

    #if DEBUG
    static let simulatedFailureFolderPrefix = "SimulatedStoreLoadFailure-"
    #endif

    /// The full app on top of a store that opened.
    static func live(persistence: PersistenceController) -> AppDependencies {
        let simulator = MarketSimulator()
        // A new or reset account records every ticker's live price as its start price.
        let repository = PortfolioRepository(
            persistenceController: persistence,
            startPriceProvider: { [weak simulator] in
                guard let simulator else { return [:] }
                var prices: [String: Decimal] = [:]
                for ticker in simulator.allTickers {
                    prices[ticker.symbol] = simulator.currentQuote(for: ticker.symbol)?.price
                }
                return prices
            }
        )
        repository.seedInitialWatchlistIfNeeded(defaultSymbols: MarketUniverse.defaultWatchlistSymbols)

        let notificationDeliverer = UserNotificationDeliverer()
        let limitOrderMatcher = LimitOrderMatcherService(
            marketSimulator: simulator,
            repository: repository,
            notificationDeliverer: notificationDeliverer
        )
        let priceAlertMonitor = PriceAlertMonitorService(
            marketSimulator: simulator,
            repository: repository,
            notificationDeliverer: notificationDeliverer
        )

        return AppDependencies(
            marketSimulator: simulator,
            portfolioRepository: repository,
            limitOrderMatcher: limitOrderMatcher,
            priceAlertMonitor: priceAlertMonitor,
            notificationDeliverer: notificationDeliverer,
            onboardingPreferences: OnboardingPreferences()
        )
    }
}
