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

    static func live() -> AppDependencies {
        let simulator = MarketSimulator()
        let inMemory = ProcessInfo.processInfo.arguments.contains("-inMemoryPersistence")
        let persistence = PersistenceController(inMemory: inMemory)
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
