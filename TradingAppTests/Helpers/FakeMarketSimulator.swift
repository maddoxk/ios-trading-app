import Foundation
import RxRelay
import RxSwift
@testable import TradingApp

final class FakeMarketSimulator: MarketSimulatorProtocol {

    var allTickers: [Ticker]
    var defaultWatchlistTickers: [Ticker]

    let pricesRelay: BehaviorRelay<[Ticker: Quote]>
    var candleRelays: [String: [ChartRange: BehaviorRelay<[Candle]>]] = [:]

    var startCallCount = 0
    var stopCallCount = 0
    var resetDayCallCount = 0

    var prices: Observable<[Ticker: Quote]> {
        pricesRelay.asObservable()
    }

    init(
        tickers: [Ticker] = [
            Ticker(symbol: "AAPL", name: "Apple Inc.", sector: "Technology", initialPrice: Decimal(180), annualDrift: 0.1, annualVolatility: 0.2),
            Ticker(symbol: "MSFT", name: "Microsoft Corp.", sector: "Technology", initialPrice: Decimal(400), annualDrift: 0.1, annualVolatility: 0.2),
            Ticker(symbol: "NVDA", name: "NVIDIA Corp.", sector: "Semiconductors", initialPrice: Decimal(130), annualDrift: 0.2, annualVolatility: 0.3)
        ],
        defaultSymbols: [String] = ["AAPL", "MSFT"]
    ) {
        self.allTickers = tickers
        let map = Dictionary(uniqueKeysWithValues: tickers.map { ($0.symbol, $0) })
        self.defaultWatchlistTickers = defaultSymbols.compactMap { map[$0] }

        let now = Date(timeIntervalSince1970: 1_700_000_000)
        var initialQuotes: [Ticker: Quote] = [:]
        for ticker in tickers {
            initialQuotes[ticker] = Quote(
                ticker: ticker,
                price: ticker.initialPrice,
                openPrice: ticker.initialPrice,
                highPrice: ticker.initialPrice,
                lowPrice: ticker.initialPrice,
                volume: 1_000,
                timestamp: now
            )
            var ranges: [ChartRange: BehaviorRelay<[Candle]>] = [:]
            for range in ChartRange.allCases {
                ranges[range] = BehaviorRelay(value: [
                    Candle(
                        timestamp: now,
                        open: ticker.initialPrice,
                        high: ticker.initialPrice,
                        low: ticker.initialPrice,
                        close: ticker.initialPrice,
                        volume: 500
                    )
                ])
            }
            candleRelays[ticker.symbol] = ranges
        }
        self.pricesRelay = BehaviorRelay(value: initialQuotes)
    }

    func quote(for ticker: Ticker) -> Observable<Quote> {
        prices.compactMap { $0[ticker] }.distinctUntilChanged()
    }

    func candles(for ticker: Ticker, range: ChartRange) -> Observable<[Candle]> {
        candleRelays[ticker.symbol]?[range]?.asObservable() ?? .just([])
    }

    func currentQuote(for symbol: String) -> Quote? {
        guard let t = ticker(for: symbol) else { return nil }
        return pricesRelay.value[t]
    }

    func ticker(for symbol: String) -> Ticker? {
        allTickers.first { $0.symbol == symbol }
    }

    func start() { startCallCount += 1 }
    func stop() { stopCallCount += 1 }
    func resetDay() { resetDayCallCount += 1 }

    func emitQuote(symbol: String, price: Decimal, openPrice: Decimal? = nil) {
        guard let t = ticker(for: symbol) else { return }
        var map = pricesRelay.value
        let open = openPrice ?? map[t]?.openPrice ?? price
        map[t] = Quote(
            ticker: t,
            price: price,
            openPrice: open,
            highPrice: max(price, open),
            lowPrice: min(price, open),
            volume: 2_000,
            timestamp: Date()
        )
        pricesRelay.accept(map)
    }
}
