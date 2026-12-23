import Foundation

/// A market order entered as a dollar amount ("Buy $50 of COST"), worked out at one price.
///
/// Pure `Decimal` math so the live estimate and the confirm step use exactly the same rules:
/// shares are `PortfolioMath.sharesForAmount` (rounded down to 4 dp), so the real cost or
/// proceeds never go over the entered amount.
struct TradeAmountOrder: Equatable {

    /// The smallest dollar amount the sheet accepts.
    static let minimumAmount = Decimal(1)

    enum Issue: Equatable {
        case belowMinimum
        /// Selling, but the whole position is worth less than the minimum amount.
        case positionBelowMinimum
        case overBuyingPower(available: Decimal)
        case overPositionValue(value: Decimal)
        case tooSmallForAnyShares
    }

    let amount: Decimal
    let price: Decimal
    let shares: Decimal
    /// The real total: `shares × price` rounded to cents. Always `<= amount`.
    let total: Decimal
    let issue: Issue?

    var canSubmit: Bool { amount > .zero && shares > .zero && issue == nil }

    static func evaluate(
        amount: Decimal,
        price: Decimal,
        side: TradeSide,
        availableCash: Decimal,
        ownedShares: Decimal
    ) -> TradeAmountOrder {
        var shares = PortfolioMath.sharesForAmount(amount, price: price)
        // An amount equal to the cent-rounded position value can work out a hair above the
        // shares owned at low prices; never sell more than is held.
        if side == .sell { shares = min(shares, ownedShares) }
        let total = PortfolioMath.estimatedOrderTotal(shares: shares, price: price)

        let positionValue = PortfolioMath.positionMarketValue(shares: ownedShares, currentPrice: price)
        let issue: Issue?
        if amount <= .zero {
            issue = nil // Nothing entered yet: no error, but nothing to submit either.
        } else if side == .sell && ownedShares > .zero && positionValue < minimumAmount {
            // No amount can work here (it's either under $1 or over the value): point to Sell All.
            issue = .positionBelowMinimum
        } else if amount < minimumAmount {
            issue = .belowMinimum
        } else if side == .buy && amount > availableCash {
            issue = .overBuyingPower(available: availableCash)
        } else if side == .sell && amount > positionValue {
            issue = .overPositionValue(value: positionValue)
        } else if shares <= .zero {
            issue = .tooSmallForAnyShares
        } else {
            issue = nil
        }

        return TradeAmountOrder(amount: amount, price: price, shares: shares, total: total, issue: issue)
    }

    /// Plain-language copy for an issue, shown in the sheet's error callout.
    static func message(for issue: Issue, symbol: String, side: TradeSide) -> String {
        switch issue {
        case .belowMinimum:
            return "Enter at least \(Formatters.currency(minimumAmount))."
        case .positionBelowMinimum:
            return "Your \(symbol) is worth less than \(Formatters.currency(minimumAmount)). Tap Sell All to sell it."
        case .overBuyingPower(let available):
            return "That's more than your \(Formatters.currency(available)) buying power."
        case .overPositionValue(let value):
            return "You own about \(Formatters.currency(value)) of \(symbol). Enter that or less, or tap Sell All."
        case .tooSmallForAnyShares:
            return "That amount is too small to \(side == .buy ? "buy" : "sell") any of \(symbol)."
        }
    }
}
