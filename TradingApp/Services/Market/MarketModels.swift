import Foundation

struct Ticker: Hashable, Sendable {
    let symbol: String
    let name: String
    let sector: String
    let initialPrice: Decimal
    let annualDrift: Double
    let annualVolatility: Double

    func hash(into hasher: inout Hasher) {
        hasher.combine(symbol)
    }

    static func == (lhs: Ticker, rhs: Ticker) -> Bool {
        lhs.symbol == rhs.symbol
    }
}

struct Quote: Equatable, Sendable {
    let ticker: Ticker
    let price: Decimal
    let openPrice: Decimal
    let highPrice: Decimal
    let lowPrice: Decimal
    let volume: Int
    let timestamp: Date

    var change: Decimal {
        price - openPrice
    }

    var changePercent: Decimal {
        guard openPrice > .zero else { return .zero }
        return (price - openPrice) / openPrice
    }

    var isPositive: Bool {
        change >= .zero
    }
}

/// One market emission: every quote plus when the trading day they belong to started.
/// `Quote.openPrice` is the open of the day that began at `startedAt`.
struct MarketDay: Equatable, Sendable {
    let startedAt: Date
    let quotes: [Ticker: Quote]
}

struct Candle: Equatable, Sendable {
    let timestamp: Date
    var open: Decimal
    var high: Decimal
    var low: Decimal
    var close: Decimal
    var volume: Int

    var isBullish: Bool {
        close >= open
    }
}

enum ChartRange: String, CaseIterable, Sendable {
    case oneDay = "1D"
    case oneWeek = "1W"
    case oneMonth = "1M"

    var bucketDuration: TimeInterval {
        switch self {
        case .oneDay: return 5
        case .oneWeek: return 30
        case .oneMonth: return 120
        }
    }

    var historyCount: Int {
        switch self {
        case .oneDay: return 120
        case .oneWeek: return 140
        case .oneMonth: return 160
        }
    }

    var maxVisibleCandles: Int {
        switch self {
        case .oneDay: return 160
        case .oneWeek: return 180
        case .oneMonth: return 200
        }
    }
}

enum MarketUniverse {
    static let defaultWatchlistSymbols: [String] = [
        "AAPL", "MSFT", "NVDA", "AMZN", "GOOGL", "META", "TSLA", "NFLX", "AMD"
    ]

    static let allTickers: [Ticker] = [
        Ticker(symbol: "AAPL", name: "Apple Inc.", sector: "Technology", initialPrice: Decimal(string: "189.40")!, annualDrift: 0.14, annualVolatility: 0.24),
        Ticker(symbol: "MSFT", name: "Microsoft Corp.", sector: "Technology", initialPrice: Decimal(string: "418.25")!, annualDrift: 0.15, annualVolatility: 0.22),
        Ticker(symbol: "NVDA", name: "NVIDIA Corp.", sector: "Semiconductors", initialPrice: Decimal(string: "136.80")!, annualDrift: 0.24, annualVolatility: 0.44),
        Ticker(symbol: "AMZN", name: "Amazon.com Inc.", sector: "Consumer", initialPrice: Decimal(string: "207.15")!, annualDrift: 0.16, annualVolatility: 0.28),
        Ticker(symbol: "GOOGL", name: "Alphabet Inc.", sector: "Communication", initialPrice: Decimal(string: "174.60")!, annualDrift: 0.13, annualVolatility: 0.25),
        Ticker(symbol: "META", name: "Meta Platforms", sector: "Communication", initialPrice: Decimal(string: "586.10")!, annualDrift: 0.18, annualVolatility: 0.34),
        Ticker(symbol: "TSLA", name: "Tesla Inc.", sector: "Automotive", initialPrice: Decimal(string: "248.90")!, annualDrift: 0.12, annualVolatility: 0.52),
        Ticker(symbol: "NFLX", name: "Netflix Inc.", sector: "Media", initialPrice: Decimal(string: "865.40")!, annualDrift: 0.16, annualVolatility: 0.33),
        Ticker(symbol: "AMD", name: "Advanced Micro Devices", sector: "Semiconductors", initialPrice: Decimal(string: "142.75")!, annualDrift: 0.17, annualVolatility: 0.42),
        Ticker(symbol: "JPM", name: "JPMorgan Chase", sector: "Financials", initialPrice: Decimal(string: "238.50")!, annualDrift: 0.11, annualVolatility: 0.21),
        Ticker(symbol: "COST", name: "Costco Wholesale", sector: "Consumer", initialPrice: Decimal(string: "914.20")!, annualDrift: 0.13, annualVolatility: 0.19),
        Ticker(symbol: "V", name: "Visa Inc.", sector: "Financials", initialPrice: Decimal(string: "306.80")!, annualDrift: 0.12, annualVolatility: 0.18),
        Ticker(symbol: "DIS", name: "Walt Disney Co.", sector: "Media", initialPrice: Decimal(string: "112.40")!, annualDrift: 0.08, annualVolatility: 0.29),
        Ticker(symbol: "UBER", name: "Uber Technologies", sector: "Technology", initialPrice: Decimal(string: "74.30")!, annualDrift: 0.14, annualVolatility: 0.36)
    ]

    static let defaultWatchlistTickers: [Ticker] = {
        let map = Dictionary(uniqueKeysWithValues: allTickers.map { ($0.symbol, $0) })
        return defaultWatchlistSymbols.compactMap { map[$0] }
    }()
}
