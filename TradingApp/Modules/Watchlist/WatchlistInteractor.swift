import Foundation
import RxSwift

final class WatchlistInteractor: WatchlistInteractorProtocol {

    private let marketSimulator: MarketSimulatorProtocol
    private let repository: PortfolioRepositoryProtocol

    init(
        marketSimulator: MarketSimulatorProtocol,
        repository: PortfolioRepositoryProtocol
    ) {
        self.marketSimulator = marketSimulator
        self.repository = repository
    }

    var watchlistQuotes: Observable<[WatchlistQuoteItem]> {
        Observable.combineLatest(repository.watchlist, marketSimulator.prices)
            .flatMapLatest { [weak self] entries, quotesMap -> Observable<[WatchlistQuoteItem]> in
                guard let self else { return .just([]) }
                let orderedEntries = entries.sorted { $0.sortIndex < $1.sortIndex }
                if orderedEntries.isEmpty {
                    return .just([])
                }

                // Fetch latest 1D candle closes for sparklines of each tracked ticker.
                let itemObservables: [Observable<WatchlistQuoteItem?>] = orderedEntries.map { entry in
                    guard let ticker = self.marketSimulator.ticker(for: entry.symbol),
                          let quote = quotesMap[ticker] else {
                        return .just(nil)
                    }
                    return self.marketSimulator.candles(for: ticker, range: .oneDay)
                        .take(1)
                        .map { candles in
                            let closes = candles.suffix(36).map { $0.close.doubleValue }
                            return WatchlistQuoteItem(
                                ticker: ticker,
                                quote: quote,
                                sparklineCloses: closes.isEmpty ? [quote.price.doubleValue] : closes
                            )
                        }
                }

                return Observable.combineLatest(itemObservables)
                    .map { $0.compactMap { $0 } }
            }
    }

    var availableUniverse: Observable<[WatchlistUniverseItem]> {
        repository.watchlist.map { [weak self] entries in
            guard let self else { return [] }
            let tracked = Set(entries.map(\.symbol))
            return self.marketSimulator.allTickers.map { ticker in
                WatchlistUniverseItem(
                    symbol: ticker.symbol,
                    name: ticker.name,
                    sector: ticker.sector,
                    isInWatchlist: tracked.contains(ticker.symbol)
                )
            }
        }
    }

    func addTicker(symbol: String) {
        repository.addToWatchlist(symbol: symbol)
    }

    func removeTicker(symbol: String) {
        repository.removeFromWatchlist(symbol: symbol)
    }

    func reorderTickers(symbols: [String]) {
        repository.reorderWatchlist(symbols: symbols)
    }

    func resetDay() {
        marketSimulator.resetDay()
    }
}
