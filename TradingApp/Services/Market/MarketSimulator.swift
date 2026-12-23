import Foundation
import RxCocoa
import RxRelay
import RxSwift

protocol MarketSimulatorProtocol: AnyObject {
    var allTickers: [Ticker] { get }
    var defaultWatchlistTickers: [Ticker] { get }
    var prices: Observable<[Ticker: Quote]> { get }
    /// When the current simulated trading day began: app launch, or the last `resetDay()`.
    /// Every `Quote.openPrice` is that day's open.
    var dayStartedAt: Date { get }
    /// The same quotes as `prices`, each emission paired with the day they belong to, so a new
    /// open is never seen with an old day start (or the other way round).
    var marketDay: Observable<MarketDay> { get }
    func quote(for ticker: Ticker) -> Observable<Quote>
    func candles(for ticker: Ticker, range: ChartRange) -> Observable<[Candle]>
    func currentQuote(for symbol: String) -> Quote?
    func ticker(for symbol: String) -> Ticker?
    func start()
    func stop()
    func resetDay()
}

/// Deterministic Geometric Brownian Motion market simulator.
/// Single source of truth for all simulated prices and OHLC candle series.
final class MarketSimulator: MarketSimulatorProtocol {

    let allTickers: [Ticker]
    let defaultWatchlistTickers: [Ticker]

    private let tickInterval: TimeInterval
    private let queue = DispatchQueue(label: "com.tradingapp.marketsimulator", qos: .userInitiated)
    private var generator: SeededGenerator
    private var timer: DispatchSourceTimer?

    private var tickerBySymbol: [String: Ticker] = [:]
    private var currentPricesDouble: [String: Double] = [:]
    private var openPricesDecimal: [String: Decimal] = [:]
    private var highPricesDecimal: [String: Decimal] = [:]
    private var lowPricesDecimal: [String: Decimal] = [:]
    private var volumes: [String: Int] = [:]
    private var aggregators: [String: [ChartRange: CandleAggregator]] = [:]

    private let now: () -> Date
    /// Quotes and the day start live in one relay and are only written together on `queue`, so
    /// every emission (and every read) pairs the open prices with the day they belong to.
    private let marketRelay: BehaviorRelay<MarketDay>
    private var candleRelays: [String: [ChartRange: BehaviorRelay<[Candle]>]] = [:]

    lazy var prices: Observable<[Ticker: Quote]> = {
        marketRelay.map(\.quotes).share(replay: 1, scope: .whileConnected)
    }()

    var marketDay: Observable<MarketDay> {
        marketRelay.asObservable()
    }

    var dayStartedAt: Date {
        marketRelay.value.startedAt
    }

    init(
        tickers: [Ticker] = MarketUniverse.allTickers,
        defaultWatchlistSymbols: [String] = MarketUniverse.defaultWatchlistSymbols,
        seed: UInt64 = 42_2026,
        tickInterval: TimeInterval = 0.5,
        referenceDate: Date = Date(),
        now: @escaping () -> Date = Date.init
    ) {
        self.allTickers = tickers
        let map = Dictionary(uniqueKeysWithValues: tickers.map { ($0.symbol, $0) })
        self.tickerBySymbol = map
        self.defaultWatchlistTickers = defaultWatchlistSymbols.compactMap { map[$0] }
        self.generator = SeededGenerator(seed: seed)
        self.tickInterval = tickInterval
        self.now = now
        self.marketRelay = BehaviorRelay(value: MarketDay(startedAt: referenceDate, quotes: [:]))

        seedInitialHistory(referenceDate: referenceDate)
    }

    deinit {
        stop()
    }

    func quote(for ticker: Ticker) -> Observable<Quote> {
        prices
            .compactMap { $0[ticker] }
            .distinctUntilChanged()
    }

    func candles(for ticker: Ticker, range: ChartRange) -> Observable<[Candle]> {
        if let relay = candleRelays[ticker.symbol]?[range] {
            return relay.asObservable()
        }
        return .just([])
    }

    func currentQuote(for symbol: String) -> Quote? {
        guard let ticker = tickerBySymbol[symbol] else { return nil }
        return marketRelay.value.quotes[ticker]
    }

    func ticker(for symbol: String) -> Ticker? {
        tickerBySymbol[symbol]
    }

    func start() {
        queue.async { [weak self] in
            guard let self, self.timer == nil else { return }
            let timer = DispatchSource.makeTimerSource(queue: self.queue)
            let intervalMs = max(50, Int(self.tickInterval * 1000))
            timer.schedule(deadline: .now() + .milliseconds(intervalMs), repeating: .milliseconds(intervalMs))
            timer.setEventHandler { [weak self] in
                self?.advanceTickLocked(at: Date())
            }
            self.timer = timer
            timer.resume()
        }
    }

    func stop() {
        queue.sync {
            timer?.cancel()
            timer = nil
        }
    }

    func resetDay() {
        queue.async { [weak self] in
            guard let self else { return }
            let now = self.now()
            var updatedQuotes: [Ticker: Quote] = [:]
            for ticker in self.allTickers {
                let currentDouble = self.currentPricesDouble[ticker.symbol] ?? ticker.initialPrice.doubleValue
                let currentPrice = Self.roundedPrice(currentDouble)
                self.openPricesDecimal[ticker.symbol] = currentPrice
                self.highPricesDecimal[ticker.symbol] = currentPrice
                self.lowPricesDecimal[ticker.symbol] = currentPrice
                self.volumes[ticker.symbol] = 1_000
                updatedQuotes[ticker] = Quote(
                    ticker: ticker,
                    price: currentPrice,
                    openPrice: currentPrice,
                    highPrice: currentPrice,
                    lowPrice: currentPrice,
                    volume: 1_000,
                    timestamp: now
                )
            }
            // The new day start ships in the same emission as the reset opens.
            self.marketRelay.accept(MarketDay(startedAt: now, quotes: updatedQuotes))
        }
    }

    /// Synchronous deterministic step exposed for unit testing without timer waits.
    func step(at timestamp: Date) {
        queue.sync {
            advanceTickLocked(at: timestamp)
        }
    }

    // MARK: - Private Simulation

    private func seedInitialHistory(referenceDate: Date) {
        var initialQuotes: [Ticker: Quote] = [:]

        for ticker in allTickers {
            var rangeAggregators: [ChartRange: CandleAggregator] = [:]
            var rangeRelays: [ChartRange: BehaviorRelay<[Candle]>] = [:]

            // Generate 1M, 1W, 1D historical candles so charts are rich and never empty.
            var latestCloseDecimal = ticker.initialPrice
            var latestCloseDouble = ticker.initialPrice.doubleValue

            for range in ChartRange.allCases.reversed() {
                let count = range.historyCount
                let bucket = range.bucketDuration
                let startEpoch = floor(referenceDate.timeIntervalSince1970 / bucket) * bucket - Double(count - 1) * bucket

                var price = ticker.initialPrice.doubleValue * 0.96
                let stepDt = dtForHistory(range: range)
                var history: [Candle] = []
                history.reserveCapacity(count)

                for idx in 0..<count {
                    let candleDate = Date(timeIntervalSince1970: startEpoch + Double(idx) * bucket)
                    let openDec = Self.roundedPrice(price)
                    var highVal = price
                    var lowVal = price

                    // Simulate 4 intra-candle price movements to form natural wicks.
                    for _ in 0..<4 {
                        price = nextGBMPrice(
                            current: price,
                            drift: ticker.annualDrift,
                            volatility: ticker.annualVolatility,
                            dt: stepDt / 4.0
                        )
                        highVal = max(highVal, price)
                        lowVal = min(lowVal, price)
                    }

                    let closeDec = Self.roundedPrice(price)
                    let highDec = max(Self.roundedPrice(highVal), max(openDec, closeDec))
                    let lowDec = min(Self.roundedPrice(lowVal), min(openDec, closeDec))
                    let vol = Int(200 + (generator.next() % 1800))

                    history.append(Candle(
                        timestamp: candleDate,
                        open: openDec,
                        high: highDec,
                        low: lowDec,
                        close: closeDec,
                        volume: vol
                    ))
                }

                if range == .oneDay, let last = history.last {
                    latestCloseDecimal = last.close
                    latestCloseDouble = last.close.doubleValue
                }

                let aggregator = CandleAggregator(
                    bucketDuration: bucket,
                    maxCandles: range.maxVisibleCandles,
                    initialCandles: history
                )
                rangeAggregators[range] = aggregator
                rangeRelays[range] = BehaviorRelay(value: aggregator.candles)
            }

            // Align 1W and 1M final close to match 1D current price for cross-range consistency.
            for range in ChartRange.allCases where range != .oneDay {
                if let agg = rangeAggregators[range] {
                    agg.appendTick(price: latestCloseDecimal, timestamp: referenceDate, volume: 0)
                    rangeRelays[range]?.accept(agg.candles)
                }
            }

            aggregators[ticker.symbol] = rangeAggregators
            candleRelays[ticker.symbol] = rangeRelays

            let dayCandles = rangeAggregators[.oneDay]?.candles ?? []
            let dayOpen = dayCandles.dropLast(min(20, max(0, dayCandles.count - 1))).last?.open ?? latestCloseDecimal
            let dayHigh = max(dayCandles.suffix(20).map(\.high).max() ?? latestCloseDecimal, latestCloseDecimal)
            let dayLow = min(dayCandles.suffix(20).map(\.low).min() ?? latestCloseDecimal, latestCloseDecimal)

            currentPricesDouble[ticker.symbol] = latestCloseDouble
            openPricesDecimal[ticker.symbol] = dayOpen
            highPricesDecimal[ticker.symbol] = dayHigh
            lowPricesDecimal[ticker.symbol] = dayLow
            volumes[ticker.symbol] = 12_400

            initialQuotes[ticker] = Quote(
                ticker: ticker,
                price: latestCloseDecimal,
                openPrice: dayOpen,
                highPrice: dayHigh,
                lowPrice: dayLow,
                volume: 12_400,
                timestamp: referenceDate
            )
        }

        marketRelay.accept(MarketDay(startedAt: referenceDate, quotes: initialQuotes))
    }

    private func advanceTickLocked(at timestamp: Date) {
        // Scale dt so 500ms live ticks exhibit lively intraday movement (~1-8 bps per tick).
        let liveDt = 1.0 / (252.0 * 120.0)
        var nextQuotes: [Ticker: Quote] = [:]

        for ticker in allTickers {
            let previousDouble = currentPricesDouble[ticker.symbol] ?? ticker.initialPrice.doubleValue
            let nextDouble = nextGBMPrice(
                current: previousDouble,
                drift: ticker.annualDrift,
                volatility: ticker.annualVolatility,
                dt: liveDt
            )
            currentPricesDouble[ticker.symbol] = nextDouble
            let priceDec = Self.roundedPrice(nextDouble)

            let openDec = openPricesDecimal[ticker.symbol] ?? priceDec
            let highDec = max(highPricesDecimal[ticker.symbol] ?? priceDec, priceDec)
            let lowDec = min(lowPricesDecimal[ticker.symbol] ?? priceDec, priceDec)
            let tickVol = Int(25 + (generator.next() % 250))
            let totalVol = (volumes[ticker.symbol] ?? 0) + tickVol

            highPricesDecimal[ticker.symbol] = highDec
            lowPricesDecimal[ticker.symbol] = lowDec
            volumes[ticker.symbol] = totalVol

            nextQuotes[ticker] = Quote(
                ticker: ticker,
                price: priceDec,
                openPrice: openDec,
                highPrice: highDec,
                lowPrice: lowDec,
                volume: totalVol,
                timestamp: timestamp
            )

            if let rangeAggs = aggregators[ticker.symbol],
               let relays = candleRelays[ticker.symbol] {
                for range in ChartRange.allCases {
                    if let agg = rangeAggs[range] {
                        let updated = agg.appendTick(price: priceDec, timestamp: timestamp, volume: tickVol)
                        relays[range]?.accept(updated)
                    }
                }
            }
        }

        marketRelay.accept(MarketDay(startedAt: marketRelay.value.startedAt, quotes: nextQuotes))
    }

    private func nextGBMPrice(current: Double, drift: Double, volatility: Double, dt: Double) -> Double {
        let z = generator.nextStandardNormal()
        let exponent = (drift - 0.5 * volatility * volatility) * dt + volatility * sqrt(dt) * z
        return max(0.01, current * exp(exponent))
    }

    private func dtForHistory(range: ChartRange) -> Double {
        switch range {
        case .oneDay: return 1.0 / (252.0 * 78.0)
        case .oneWeek: return 1.0 / (252.0 * 24.0)
        case .oneMonth: return 1.0 / (252.0 * 6.0)
        }
    }

    private static func roundedPrice(_ raw: Double) -> Decimal {
        let clamped = max(0.01, raw)
        return Decimal(clamped).rounded(scale: 2)
    }
}
