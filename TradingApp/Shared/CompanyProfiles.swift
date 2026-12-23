import Foundation

/// Plain-language notes on what each company in the practice market does.
///
/// Copy rules: say what the business does, in everyday words. No performance claims, no advice,
/// nothing that dates (no "recently", revenue figures or rankings like "largest"). Strings live here
/// so they're easy to localize later.
enum CompanyProfiles {

    static let descriptions: [String: String] = [
        "AAPL": "Apple designs and sells iPhones, Mac computers, iPads and other devices, plus software and services like the App Store and iCloud.",
        "MSFT": "Microsoft makes software such as Windows and the Word and Excel apps, runs the Azure cloud computing service, and makes Xbox game consoles.",
        "NVDA": "NVIDIA designs graphics chips (GPUs) that power gaming PCs, data centers and AI computing.",
        "AMZN": "Amazon runs an online store that sells and delivers a wide range of goods, and rents out computing power to other businesses through Amazon Web Services (AWS).",
        "GOOGL": "Alphabet is the parent company of Google. It runs Google Search, YouTube, Android and Google Cloud, and makes most of its money from online ads.",
        "META": "Meta runs Facebook, Instagram and WhatsApp, and makes most of its money by showing ads to the people who use them.",
        "TSLA": "Tesla makes electric cars, along with batteries that store energy for homes and businesses, and solar panels.",
        "NFLX": "Netflix runs a subscription streaming service for TV shows and movies, and makes many of the shows and films it streams.",
        "AMD": "Advanced Micro Devices (AMD) designs computer chips, including processors (CPUs) and graphics chips (GPUs) for PCs, game consoles and data centers.",
        "JPM": "JPMorgan Chase is a bank. It offers checking and savings accounts, credit cards and loans, and helps companies raise money and invest.",
        "COST": "Costco runs membership warehouse stores that sell groceries, household goods and more, often in bulk sizes.",
        "V": "Visa runs a payments network that lets shoppers pay by card and moves the money between the shopper's bank and the store's bank.",
        "DIS": "The Walt Disney Company makes movies and TV shows, runs theme parks and resorts, and offers the Disney+ streaming service.",
        "UBER": "Uber runs an app that connects riders with drivers for trips, and delivers food and groceries through Uber Eats."
    ]

    static func description(for symbol: String) -> String? {
        descriptions[symbol]
    }
}

/// A plain-language bucket for how much a stock's simulated price tends to move.
///
/// The bands bucket the `annualVolatility` each ticker is configured with in `MarketUniverse`,
/// the same number `MarketSimulator` uses for its random walk. They describe this practice
/// market's settings, not real-world data. If the universe is retuned, the per-ticker band test
/// flags the change.
enum PriceSwingBand: Int, CaseIterable {
    case calmer = 1
    case moderate = 2
    case bumpier = 3

    /// Annual volatility at or above this is `.moderate` (below it is `.calmer`).
    static let moderateThreshold = 0.25
    /// Annual volatility at or above this is `.bumpier`.
    static let bumpierThreshold = 0.40

    static func band(forAnnualVolatility volatility: Double) -> PriceSwingBand {
        if volatility >= bumpierThreshold { return .bumpier }
        if volatility >= moderateThreshold { return .moderate }
        return .calmer
    }

    /// Filled segments on the 3-segment meter.
    var level: Int { rawValue }

    static var levelCount: Int { allCases.count }

    var title: String {
        switch self {
        case .calmer: return "Calmer"
        case .moderate: return "Moderate"
        case .bumpier: return "Bumpier"
        }
    }

    var explainer: String {
        switch self {
        case .calmer: return "In this practice market, this price moves less day to day than most."
        case .moderate: return "In this practice market, this price moves a medium amount day to day."
        case .bumpier: return "In this practice market, this price moves more day to day than most."
        }
    }

    /// The meter's caption, shown beside its info button and spoken before the band.
    static let caption = "Price swings"

    var accessibilityLabel: String { "\(Self.caption): \(title)" }
}
