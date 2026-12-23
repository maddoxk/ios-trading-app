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
            repository.limitOrders,
            repository.priceAlerts,
            marketSimulator.marketDay
        )
        .map { account, positions, orders, limitOrders, priceAlerts, market in
            var bySymbol: [String: Quote] = [:]
            for (ticker, quote) in market.quotes {
                bySymbol[ticker.symbol] = quote
            }
            return PortfolioSnapshotData(
                account: account,
                positions: positions,
                orders: orders,
                limitOrders: limitOrders,
                priceAlerts: priceAlerts,
                quotesBySymbol: bySymbol,
                dayStartedAt: market.startedAt
            )
        }
    }

    func cancelLimitOrder(id: UUID) -> Single<Void> {
        repository.cancelLimitOrder(id: id)
    }

    func deletePriceAlert(id: UUID) {
        repository.deletePriceAlert(id: id)
    }
}
