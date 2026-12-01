import Foundation

/// Composition root container holding shared app-wide services injected into VIPER builders.
/// No singletons: created once in `SceneDelegate` and passed explicitly to every module builder.
struct AppDependencies {
    let marketSimulator: MarketSimulatorProtocol
    let portfolioRepository: PortfolioRepositoryProtocol

    static func live() -> AppDependencies {
        let simulator = MarketSimulator()
        let repository = InMemoryPortfolioRepository()
        repository.seedInitialWatchlistIfNeeded(defaultSymbols: MarketUniverse.defaultWatchlistSymbols)
        return AppDependencies(
            marketSimulator: simulator,
            portfolioRepository: repository
        )
    }
}
