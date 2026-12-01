import Foundation
import RxSwift

final class PortfolioInteractor: PortfolioInteractorProtocol {

    private let marketSimulator: MarketSimulatorProtocol
    private let repository: PortfolioRepositoryProtocol

    init(
        marketSimulator: MarketSimulatorProtocol,
        repository: PortfolioRepositoryProtocol
    ) {
        self.marketSimulator = marketSimulator
        self.repository = repository
    }

    var portfolioSnapshot: Observable<PortfolioSnapshotData> {
        Observable.combineLatest(
            repository.account,
            repository.positions,
            repository.orders,
            marketSimulator.prices
        )
        .map { account, positions, orders, quotesMap in
            var bySymbol: [String: Quote] = [:]
            for (ticker, quote) in quotesMap {
                bySymbol[ticker.symbol] = quote
            }
            return PortfolioSnapshotData(
                account: account,
                positions: positions,
                orders: orders,
                quotesBySymbol: bySymbol
            )
        }
    }
}
