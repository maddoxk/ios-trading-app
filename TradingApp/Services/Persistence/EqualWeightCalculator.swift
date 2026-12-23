import Foundation

/// What the starting balance would be worth now if it had been split evenly across stocks.
struct EqualWeightReference: Equatable {
    /// Rounded to cents.
    let value: Decimal
    /// How many stocks the split used.
    let symbolCount: Int
}

/// Equal-weight what-if: the starting balance split evenly across every stock on the account's
/// start day, bought as fractional shares at the start prices and held. No cash is left over
/// and no fees are modeled. All `Decimal`.
enum EqualWeightCalculator {

    /// Uses only symbols with a start price above zero and a current price above zero (a missing
    /// or zero price can't be valued), so the split is over those symbols alone. `nil` when none
    /// qualify or the starting balance isn't above zero.
    ///
    /// Each symbol gets `startingCash / n`, which buys `allocation / startPrice` shares (fractional,
    /// never rounded). The value is the sum of `shares × currentPrice`, rounded to cents once at
    /// the end, so unchanged prices give back exactly the starting balance.
    static func reference(
        startingCash: Decimal,
        startPrices: [String: Decimal],
        currentPrices: [String: Decimal]
    ) -> EqualWeightReference? {
        guard startingCash > .zero else { return nil }
        let usable = startPrices.compactMap { symbol, start -> (start: Decimal, current: Decimal)? in
            guard start > .zero, let current = currentPrices[symbol], current > .zero else { return nil }
            return (start, current)
        }
        guard !usable.isEmpty else { return nil }

        let count = Decimal(usable.count)
        // Σ (startingCash / n / start) × current, reordered as Σ (startingCash × current / start) / n
        // so no intermediate is cut to Decimal's 38 digits before the multiply. A price that
        // hasn't moved then cancels out exactly ($10,000 / 14 at $914.20 comes back as $10,000.00).
        let total = usable.reduce(Decimal.zero) { sum, pair in
            sum + startingCash * pair.current / pair.start
        } / count
        return EqualWeightReference(value: total.rounded(scale: 2), symbolCount: usable.count)
    }
}
