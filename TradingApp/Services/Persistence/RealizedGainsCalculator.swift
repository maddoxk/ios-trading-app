import Foundation

/// What one sale made or lost, measured against the average cost held at the time of the sale.
struct RealizedSale: Equatable {
    let orderId: UUID
    /// What the sold shares cost at the average cost held then, rounded to cents.
    let costBasis: Decimal
    /// `(sellPrice - avgCost) × shares`, rounded to cents. Positive is a gain, negative a loss.
    let realizedAmount: Decimal
    /// `(sellPrice - avgCost) / avgCost`, e.g. 0.083 for +8.3%. Zero when the average cost is zero.
    let realizedPercent: Decimal
}

/// The result of replaying the whole order ledger.
struct RealizedGains: Equatable {
    /// One entry per sell that had shares to sell. Buys have no entry.
    let salesByOrderId: [UUID: RealizedSale]
    /// Sum of every sale's `realizedAmount`.
    let total: Decimal
    /// Shares and average cost still held per symbol after the replay. These match the
    /// repository's stored positions, which is how tests prove the replay uses the same rules.
    let heldPositions: [String: PositionRecord]

    static let empty = RealizedGains(salesByOrderId: [:], total: .zero, heldPositions: [:])
}

/// Pure `Decimal` realized gain/loss, derived from the order ledger instead of stored.
///
/// The replay follows `PortfolioRepository.applyTrade` exactly, so the running average cost
/// always equals the stored `Position.avgCost`:
/// - Buy with nothing held: average cost is the price rounded to 4 decimal places.
/// - Buy while holding: `PortfolioMath.weightedAverageCost` (also 4 decimal places).
/// - Sell: average cost doesn't change. Selling every share clears the symbol, so a later
///   buy starts a fresh average cost, the same way the repository deletes the position.
enum RealizedGainsCalculator {

    /// Orders can come in any order (the repository emits newest first). They're replayed by
    /// `filledAt`, oldest first; orders filled at the same instant keep their input order.
    static func calculate(_ orders: [OrderRecord]) -> RealizedGains {
        var held: [String: PositionRecord] = [:]
        var sales: [UUID: RealizedSale] = [:]
        var total = Decimal.zero

        for order in inFillOrder(orders) {
            switch order.side {
            case .buy:
                if let position = held[order.symbol] {
                    let avgCost = PortfolioMath.weightedAverageCost(
                        existingShares: position.shares,
                        existingAvgCost: position.avgCost,
                        addedShares: order.shares,
                        fillPrice: order.price
                    )
                    held[order.symbol] = PositionRecord(
                        symbol: order.symbol,
                        shares: position.shares + order.shares,
                        avgCost: avgCost
                    )
                } else {
                    held[order.symbol] = PositionRecord(
                        symbol: order.symbol,
                        shares: order.shares,
                        avgCost: order.price.rounded(scale: 4)
                    )
                }

            case .sell:
                // The repository rejects a sell with nothing held, so there's nothing to measure.
                guard let position = held[order.symbol] else { continue }
                // Same formulas as a held position's gain/loss, with the sell price as the price.
                let amount = PortfolioMath.positionUnrealizedPnL(
                    shares: order.shares,
                    avgCost: position.avgCost,
                    currentPrice: order.price
                )
                sales[order.id] = RealizedSale(
                    orderId: order.id,
                    costBasis: PortfolioMath.estimatedOrderTotal(shares: order.shares, price: position.avgCost),
                    realizedAmount: amount,
                    realizedPercent: PortfolioMath.positionUnrealizedPnLPercent(
                        avgCost: position.avgCost,
                        currentPrice: order.price
                    )
                )
                total += amount

                let remaining = position.shares - order.shares
                held[order.symbol] = remaining > .zero
                    ? PositionRecord(symbol: order.symbol, shares: remaining, avgCost: position.avgCost)
                    : nil
            }
        }

        return RealizedGains(salesByOrderId: sales, total: total, heldPositions: held)
    }

    /// `orders` sorted by `filledAt`, oldest first.
    ///
    /// Ties shouldn't happen in practice: each fill stamps its own `Date()` on the repository's
    /// serial writer. The offset tie-break makes this a stable sort anyway (Swift's `sorted`
    /// doesn't promise stability), so orders with equal `filledAt` keep their input order.
    static func inFillOrder(_ orders: [OrderRecord]) -> [OrderRecord] {
        orders.enumerated().sorted { lhs, rhs in
            lhs.element.filledAt != rhs.element.filledAt
                ? lhs.element.filledAt < rhs.element.filledAt
                : lhs.offset < rhs.offset
        }.map(\.element)
    }
}
