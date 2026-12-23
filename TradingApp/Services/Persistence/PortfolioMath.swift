import Foundation

/// Pure `Decimal` portfolio and ledger calculations.
enum PortfolioMath {

    static func estimatedOrderTotal(shares: Decimal, price: Decimal) -> Decimal {
        (shares * price).rounded(scale: 2)
    }

    /// Shares a dollar amount buys (or sells) at `price`, rounded **down** to 4 decimal places.
    ///
    /// Rounding down keeps `shares × price ≤ amount`, so for an amount in whole cents the
    /// cent-rounded `estimatedOrderTotal` can never go over what the user entered.
    /// Returns zero for a non-positive amount or price.
    static func sharesForAmount(_ amount: Decimal, price: Decimal) -> Decimal {
        guard amount > .zero, price > .zero else { return .zero }
        return (amount / price).rounded(scale: 4, mode: .down)
    }

    static func weightedAverageCost(
        existingShares: Decimal,
        existingAvgCost: Decimal,
        addedShares: Decimal,
        fillPrice: Decimal
    ) -> Decimal {
        let totalShares = existingShares + addedShares
        guard totalShares > .zero else { return .zero }
        let existingCost = existingShares * existingAvgCost
        let addedCost = addedShares * fillPrice
        return ((existingCost + addedCost) / totalShares).rounded(scale: 4)
    }

    static func positionMarketValue(shares: Decimal, currentPrice: Decimal) -> Decimal {
        (shares * currentPrice).rounded(scale: 2)
    }

    static func positionUnrealizedPnL(
        shares: Decimal,
        avgCost: Decimal,
        currentPrice: Decimal
    ) -> Decimal {
        ((currentPrice - avgCost) * shares).rounded(scale: 2)
    }

    static func positionUnrealizedPnLPercent(
        avgCost: Decimal,
        currentPrice: Decimal
    ) -> Decimal {
        guard avgCost > .zero else { return .zero }
        return (currentPrice - avgCost) / avgCost
    }

    static func totalEquity(
        cash: Decimal,
        positions: [PositionRecord],
        quotesBySymbol: [String: Quote]
    ) -> Decimal {
        let positionsValue = positions.reduce(Decimal.zero) { sum, position in
            let price = quotesBySymbol[position.symbol]?.price ?? position.avgCost
            return sum + positionMarketValue(shares: position.shares, currentPrice: price)
        }
        return (cash + positionsValue).rounded(scale: 2)
    }

    static func totalUnrealizedPnL(
        positions: [PositionRecord],
        quotesBySymbol: [String: Quote]
    ) -> Decimal {
        positions.reduce(Decimal.zero) { sum, position in
            let price = quotesBySymbol[position.symbol]?.price ?? position.avgCost
            return sum + positionUnrealizedPnL(
                shares: position.shares,
                avgCost: position.avgCost,
                currentPrice: price
            )
        }.rounded(scale: 2)
    }

    static func validateTrade(
        request: TradeRequest,
        availableCash: Decimal,
        ownedShares: Decimal
    ) -> TradeError? {
        guard request.shares > .zero else {
            return .invalidShareQuantity
        }
        guard request.price > .zero else {
            return .invalidPrice
        }
        switch request.side {
        case .buy:
            let total = estimatedOrderTotal(shares: request.shares, price: request.price)
            if total > availableCash {
                return .insufficientBuyingPower(required: total, available: availableCash)
            }
        case .sell:
            if request.shares > ownedShares {
                return .insufficientShares(requested: request.shares, available: ownedShares)
            }
        }
        return nil
    }
}
