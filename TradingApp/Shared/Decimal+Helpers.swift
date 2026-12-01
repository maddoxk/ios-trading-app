import Foundation

extension Decimal {
    /// Converts `Decimal` to `Double` for Core Graphics geometry and non-ledger display math.
    var doubleValue: Double {
        NSDecimalNumber(decimal: self).doubleValue
    }

    /// Rounds the decimal value to `scale` fractional digits using banker's or plain rounding.
    func rounded(scale: Int = 2, mode: NSDecimalNumber.RoundingMode = .plain) -> Decimal {
        var value = self
        var result = Decimal()
        NSDecimalRound(&result, &value, scale, mode)
        return result
    }

    var isPositive: Bool {
        self > .zero
    }

    var isNegative: Bool {
        self < .zero
    }
}
