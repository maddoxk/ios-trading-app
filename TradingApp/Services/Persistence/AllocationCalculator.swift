import Foundation

/// One slice of the portfolio mix: a sector (or Cash) with its dollar value and displayed percent.
struct AllocationSlice: Equatable {
    let name: String
    let isCash: Bool
    /// Market value in dollars, rounded to cents.
    let value: Decimal
    /// Whole-number percent of the total. The percents of all slices always add up to exactly 100.
    let percent: Decimal
}

/// Pure `Decimal` breakdown of a portfolio by sector, with cash as its own slice.
enum AllocationCalculator {

    static let cashName = "Cash"
    static let otherSectorName = "Other"

    /// Symbol to sector for every ticker the app knows about.
    static let defaultSectorBySymbol: [String: String] = sectorLookup(MarketUniverse.allTickers)

    static func sectorLookup(_ tickers: [Ticker]) -> [String: String] {
        Dictionary(tickers.map { ($0.symbol, $0.sector) }, uniquingKeysWith: { first, _ in first })
    }

    /// Sector slices sorted by value (largest first, ties by name), then Cash last.
    ///
    /// - Positions in the same sector are added together.
    /// - A missing quote falls back to average cost, the same way `PortfolioMath.totalEquity` does.
    /// - Symbols with no known sector go to "Other".
    /// - With no positions (or nothing of value), the result is a single 100% Cash slice.
    static func slices(
        cash: Decimal,
        positions: [PositionRecord],
        quotesBySymbol: [String: Quote],
        sectorBySymbol: [String: String] = defaultSectorBySymbol
    ) -> [AllocationSlice] {
        var valueBySector: [String: Decimal] = [:]
        for position in positions where position.shares > .zero {
            let price = quotesBySymbol[position.symbol]?.price ?? position.avgCost
            let value = PortfolioMath.positionMarketValue(shares: position.shares, currentPrice: price)
            guard value > .zero else { continue }
            let sector = sectorBySymbol[position.symbol] ?? otherSectorName
            valueBySector[sector, default: .zero] += value
        }

        let sectors = valueBySector
            .map { (name: $0.key, value: $0.value) }
            .sorted { $0.value != $1.value ? $0.value > $1.value : $0.name < $1.name }
        let cashValue = max(cash, .zero).rounded(scale: 2)

        guard !sectors.isEmpty else {
            return [AllocationSlice(name: cashName, isCash: true, value: cashValue, percent: 100)]
        }

        var entries = sectors.map { (name: $0.name, isCash: false, value: $0.value) }
        if cashValue > .zero {
            entries.append((name: cashName, isCash: true, value: cashValue))
        }
        let percents = largestRemainderPercents(entries.map(\.value))
        return zip(entries, percents).map { entry, percent in
            AllocationSlice(name: entry.name, isCash: entry.isCash, value: entry.value, percent: percent)
        }
    }

    /// Whole-number percents of `values` that always add up to exactly 100.
    ///
    /// Largest-remainder method: every share is rounded down, then the leftover points go one each
    /// to the shares that lost the most in rounding (ties go to the earlier value).
    /// Returns all zeros when the total is not positive.
    static func largestRemainderPercents(_ values: [Decimal]) -> [Decimal] {
        let clamped = values.map { max($0, .zero) }
        let total = clamped.reduce(Decimal.zero, +)
        guard total > .zero else { return clamped.map { _ in .zero } }

        let exact = clamped.map { $0 * 100 / total }
        var floors = exact.map { $0.rounded(scale: 0, mode: .down) }
        let assigned = floors.reduce(Decimal.zero, +)
        let leftover = Int(truncating: NSDecimalNumber(decimal: 100 - assigned))

        let byRemainder = exact.indices.sorted { lhs, rhs in
            let left = exact[lhs] - floors[lhs]
            let right = exact[rhs] - floors[rhs]
            return left != right ? left > right : lhs < rhs
        }
        for index in byRemainder.prefix(max(leftover, 0)) {
            floors[index] += 1
        }
        return floors
    }
}

/// A plain-language note about how spread out the user's stock money is.
///
/// Weights are over stocks only (cash is left out), so "68%" means 68% of the money in stocks.
/// The copy explains; it never predicts or tells the user what to buy.
enum AllocationInsight: Equatable {
    case allCash
    case singleSector(name: String)
    case concentrated(name: String, percent: Decimal)
    case wellSpread(sectorCount: Int, largestPercent: Decimal)
    case neutral(name: String, percent: Decimal)

    /// The largest sector at or above this share of stock money is called concentrated.
    static let concentratedThreshold: Decimal = 50
    /// With at least `spreadMinimumSectors` sectors, a largest sector at or below this is "nicely spread".
    static let spreadMaximumThreshold: Decimal = 35
    static let spreadMinimumSectors = 3

    /// Rules, checked in order (single sector first, since one sector is always 100%):
    /// no stocks, one sector, largest >= 50%, largest <= 35% across 3+ sectors, otherwise neutral.
    static func evaluate(_ slices: [AllocationSlice]) -> AllocationInsight {
        let sectors = slices.filter { !$0.isCash && $0.value > .zero }
        // On a tie the first sector wins, matching the calculator's sorted order.
        guard let largestIndex = sectors.indices.max(by: { sectors[$0].value < sectors[$1].value }) else {
            return .allCash
        }
        let largest = sectors[largestIndex]
        guard sectors.count > 1 else { return .singleSector(name: largest.name) }

        // Percents of stock money only, using the same sum-to-100 rounding as the legend.
        let percents = AllocationCalculator.largestRemainderPercents(sectors.map(\.value))
        let largestPercent = percents[largestIndex]

        if largestPercent >= concentratedThreshold {
            return .concentrated(name: largest.name, percent: largestPercent)
        }
        if largestPercent <= spreadMaximumThreshold && sectors.count >= spreadMinimumSectors {
            return .wellSpread(sectorCount: sectors.count, largestPercent: largestPercent)
        }
        return .neutral(name: largest.name, percent: largestPercent)
    }

    var message: String {
        switch self {
        case .allCash:
            return "You're all in cash. Buy a stock to see how your portfolio is spread."
        case .singleSector(let name):
            return "All of your money in stocks is in \(Self.inPhrase(name)). When that industry has a bad day, all of your stocks feel it."
        case .concentrated(let name, let percent):
            return "\(Self.percentText(percent)) of your money in stocks is in \(Self.inPhrase(name)). Spreading across more sectors can reduce how much one industry's bad day affects you."
        case .wellSpread(let count, let largest):
            return "Nicely spread: your money in stocks is across \(count) sectors, and none is more than \(Self.percentText(largest))."
        case .neutral(let name, let percent):
            return "Your largest sector is \(Self.subjectPhrase(name)), at \(Self.percentText(percent)) of your money in stocks."
        }
    }

    /// "... is in Technology" / "... is in a sector the app doesn't list".
    private static func inPhrase(_ sector: String) -> String {
        sector == AllocationCalculator.otherSectorName ? "a sector the app doesn't list" : sector
    }

    /// "Your largest sector is Technology" / "Your largest sector is one the app doesn't list".
    private static func subjectPhrase(_ sector: String) -> String {
        sector == AllocationCalculator.otherSectorName ? "one the app doesn't list" : sector
    }

    private static func percentText(_ percent: Decimal) -> String {
        "\(NSDecimalNumber(decimal: percent).intValue)%"
    }
}
