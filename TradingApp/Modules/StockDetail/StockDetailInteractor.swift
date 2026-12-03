import Foundation
import RxSwift

final class StockDetailInteractor: StockDetailInteractorProtocol {

    private let symbol: String
    private let marketSimulator: MarketSimulatorProtocol
    private let repository: PortfolioRepositoryProtocol

    init(
        symbol: String,
        marketSimulator: MarketSimulatorProtocol,
        repository: PortfolioRepositoryProtocol
    ) {
        self.symbol = symbol
        self.marketSimulator = marketSimulator
        self.repository = repository
    }

    var ticker: Ticker? {
        marketSimulator.ticker(for: symbol)
    }

    var quote: Observable<Quote> {
        guard let ticker else { return .empty() }
        return marketSimulator.quote(for: ticker)
    }

    var position: Observable<PositionRecord?> {
        repository.positions.map { [symbol] positions in
            positions.first { $0.symbol == symbol && $0.shares > .zero }
        }
        .distinctUntilChanged()
    }

    var alerts: Observable<[PriceAlertRecord]> {
        repository.priceAlerts.map { [symbol] alerts in
            alerts.filter { $0.symbol == symbol && $0.isActive }
        }
        .distinctUntilChanged()
    }

    func candles(for range: ChartRange) -> Observable<[Candle]> {
        guard let ticker else { return .just([]) }
        return marketSimulator.candles(for: ticker, range: range)
    }

    func deleteAlert(id: UUID) {
        repository.deletePriceAlert(id: id)
    }
}
