import Foundation

/// How one held position moved today.
struct PositionDayChange: Equatable {
    /// `shares × (price - reference)`, rounded to cents. Positive is up, negative down.
    let amount: Decimal
    /// `(price - reference) / reference`, e.g. 0.012 for +1.2%. Zero when the reference is zero.
    let percent: Decimal
}

/// How the shares the user holds moved today, per position and in total. Cash isn't included.
struct PortfolioDayChange: Equatable {
    /// One entry per held symbol with a quote. Empty when nothing is held.
    let positionsBySymbol: [String: PositionDayChange]
    /// The unrounded position changes added up, then rounded to cents once, so it can differ by a
    /// cent from the sum of the rounded per-position amounts.
    let total: Decimal
    /// `total` over what the held shares were worth at their day reference prices.
    let percent: Decimal

    static let empty = PortfolioDayChange(positionsBySymbol: [:], total: .zero, percent: .zero)
}

/// Pure `Decimal` "today" change for the Portfolio.
///
/// "Today" is the simulator's trading day (`MarketSimulatorProtocol.dayStartedAt`), the same day
/// `Quote.openPrice` belongs to, so the Portfolio and the Watchlist always agree.
///
/// Each held symbol gets a **day reference price**, built with the same average-cost pooling as
/// `PortfolioRepository.applyTrade`:
/// - Shares held when the day started count from the day's open.
/// - A buy today joins the pool at its fill price (`PortfolioMath.weightedAverageCost`), so a
///   buy never shows a made-up gain or loss.
/// - A sell today leaves the pool at the pool's running reference price, the way a sell leaves
///   `avgCost` alone. Selling every share empties the pool, so a later buy starts fresh.
///
/// The work is split in two so price ticks stay cheap: `referencePrices` replays only today's
/// fills and doesn't depend on the live price, so it only needs to run again when the ledger,
/// the positions or the day change. `change` is O(positions) and runs on every tick.
enum DayChangeCalculator {

    /// The day reference price per held symbol. Symbols without an open price are left out.
    /// Orders can come in any order; today's fills are replayed oldest first.
    static func referencePrices(
        positions: [PositionRecord],
        orders: [OrderRecord],
        dayStartedAt: Date,
        openPrices: [String: Decimal]
    ) -> [String: Decimal] {
        let todaysFills = Dictionary(
            grouping: RealizedGainsCalculator.inFillOrder(orders.filter { $0.filledAt >= dayStartedAt }),
            by: \.symbol
        )

        var references: [String: Decimal] = [:]
        for position in positions where position.shares > .zero {
            guard let open = openPrices[position.symbol] else { continue }
            let fills = todaysFills[position.symbol] ?? []

            // Shares held at the start of the day: what's held now, with today's fills undone.
            let bought = fills.filter { $0.side == .buy }.reduce(Decimal.zero) { $0 + $1.shares }
            let sold = fills.filter { $0.side == .sell }.reduce(Decimal.zero) { $0 + $1.shares }
            var poolShares = max(.zero, position.shares - bought + sold)
            var poolPrice = poolShares > .zero ? open : .zero

            for fill in fills {
                switch fill.side {
                case .buy:
                    poolPrice = poolShares > .zero
                        ? PortfolioMath.weightedAverageCost(
                            existingShares: poolShares,
                            existingAvgCost: poolPrice,
                            addedShares: fill.shares,
                            fillPrice: fill.price
                        )
                        : fill.price.rounded(scale: 4)
                    poolShares += fill.shares
                case .sell:
                    poolShares -= fill.shares
                    if poolShares <= .zero {
                        poolShares = .zero
                        poolPrice = .zero
                    }
                }
            }
            references[position.symbol] = poolShares > .zero ? poolPrice : open
        }
        return references
    }

    /// Today's change for every held position that has a reference and a price, and the total.
    static func change(
        positions: [PositionRecord],
        referencePrices: [String: Decimal],
        prices: [String: Decimal]
    ) -> PortfolioDayChange {
        var bySymbol: [String: PositionDayChange] = [:]
        var total = Decimal.zero
        var referenceValue = Decimal.zero

        for position in positions where position.shares > .zero {
            guard let reference = referencePrices[position.symbol],
                  let price = prices[position.symbol] else { continue }
            // Same formulas as the since-purchase gain/loss, with the day reference as the cost.
            bySymbol[position.symbol] = PositionDayChange(
                amount: PortfolioMath.positionUnrealizedPnL(
                    shares: position.shares,
                    avgCost: reference,
                    currentPrice: price
                ),
                percent: PortfolioMath.positionUnrealizedPnLPercent(avgCost: reference, currentPrice: price)
            )
            total += (price - reference) * position.shares
            referenceValue += reference * position.shares
        }

        return PortfolioDayChange(
            positionsBySymbol: bySymbol,
            total: total.rounded(scale: 2),
            percent: referenceValue > .zero ? total / referenceValue : .zero
        )
    }
}
