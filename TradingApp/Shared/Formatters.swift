import Foundation

/// Centralized, deterministic formatters for currency, signed changes, percentages,
/// share quantities, timestamps, and VoiceOver spoken descriptions.
enum Formatters {

    private static let currencyFormatter: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .currency
        f.currencyCode = "USD"
        f.currencySymbol = "$"
        f.minimumFractionDigits = 2
        f.maximumFractionDigits = 2
        f.locale = Locale(identifier: "en_US")
        return f
    }()

    private static let shareFormatter: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.minimumFractionDigits = 0
        f.maximumFractionDigits = 4
        f.locale = Locale(identifier: "en_US")
        return f
    }()

    private static let timeOnlyFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f
    }()

    private static let dateTimeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "MMM d, HH:mm"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f
    }()

    static func currency(_ value: Decimal) -> String {
        currencyFormatter.string(from: value as NSDecimalNumber) ?? "$0.00"
    }

    static func signedCurrency(_ value: Decimal) -> String {
        let rounded = value.rounded(scale: 2)
        if rounded > .zero {
            return "+\(currency(rounded))"
        } else if rounded < .zero {
            let absValue = -rounded
            return "-\(currency(absValue))"
        }
        return currency(.zero)
    }

    static func percent(_ ratio: Decimal) -> String {
        let pct = (ratio * Decimal(100)).rounded(scale: 2)
        let prefix = pct > .zero ? "+" : (pct < .zero ? "-" : "")
        let absPct = abs(pct).doubleValue
        return String(format: "%@%.2f%%", prefix, absPct)
    }

    static func signedDeltaAndPercent(delta: Decimal, percentRatio: Decimal) -> String {
        "\(signedCurrency(delta)) (\(percent(percentRatio)))"
    }

    static func shares(_ value: Decimal) -> String {
        shareFormatter.string(from: value.rounded(scale: 4) as NSDecimalNumber) ?? "0"
    }

    static func sharesLabel(_ value: Decimal) -> String {
        let formatted = shares(value)
        return value == Decimal(1) ? "\(formatted) share" : "\(formatted) shares"
    }

    /// A dollar amount as VoiceOver should say it: "50 dollars", "914 dollars and 22 cents",
    /// "1 dollar", "75 cents". Rounded to cents; the sign is dropped.
    static func spokenCurrency(_ value: Decimal) -> String {
        let totalCents = NSDecimalNumber(decimal: abs(value.rounded(scale: 2)) * Decimal(100)).int64Value
        let dollars = totalCents / 100
        let cents = totalCents % 100
        let dollarText = "\(dollars) \(dollars == 1 ? "dollar" : "dollars")"
        let centText = "\(cents) \(cents == 1 ? "cent" : "cents")"
        if cents == 0 { return dollarText }
        if dollars == 0 { return centText }
        return "\(dollarText) and \(centText)"
    }

    static func time(_ date: Date) -> String {
        timeOnlyFormatter.string(from: date)
    }

    static func dateTime(_ date: Date) -> String {
        dateTimeFormatter.string(from: date)
    }

    static func accessibilityPrice(name: String, price: Decimal, changePercentRatio: Decimal) -> String {
        let rounded = price.rounded(scale: 2)
        let totalCents = NSDecimalNumber(decimal: rounded * Decimal(100)).intValue
        let dollars = totalCents / 100
        let cents = abs(totalCents % 100)
        let pctValue = abs((changePercentRatio * Decimal(100)).rounded(scale: 2)).doubleValue
        let direction: String
        if changePercentRatio > .zero {
            direction = String(format: "up %.2f percent", pctValue)
        } else if changePercentRatio < .zero {
            direction = String(format: "down %.2f percent", pctValue)
        } else {
            direction = "unchanged"
        }
        return "\(name), \(dollars) dollars \(cents) cents, \(direction)"
    }
}
