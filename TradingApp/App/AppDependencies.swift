import Foundation

/// Composition root container holding shared app-wide services injected into VIPER builders.
/// No singletons: created once in `SceneDelegate` and passed explicitly to every module builder.
struct AppDependencies {
    let marketSimulator: MarketSimulatorProtocol

    static func live() -> AppDependencies {
        let simulator = MarketSimulator()
        return AppDependencies(marketSimulator: simulator)
    }
}
