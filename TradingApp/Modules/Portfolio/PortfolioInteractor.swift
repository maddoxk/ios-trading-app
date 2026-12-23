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
        // Two inputs, each internally consistent: the ledger as one value and the quotes with
        // their day start. A fill can't show up as new positions with the old orders or cash.
        // The repository re-sends an unchanged ledger after watchlist edits; those are dropped.
        Observable.combineLatest(repository.ledger.distinctUntilChanged(), marketSimulator.marketDay)
        .map { ledger, market in
            var bySymbol: [String: Quote] = [:]
            for (ticker, quote) in market.quotes {
                bySymbol[ticker.symbol] = quote
            }
            return PortfolioSnapshotData(
                account: ledger.account,
                positions: ledger.positions,
                orders: ledger.orders,
                limitOrders: ledger.limitOrders,
                priceAlerts: ledger.priceAlerts,
                startPrices: ledger.startPrices,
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
