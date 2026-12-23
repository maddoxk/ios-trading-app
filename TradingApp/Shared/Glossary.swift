import Foundation

/// Every trading term the app can explain in plain language.
/// The raw value doubles as the info button's accessibility identifier suffix (`info_<rawValue>`).
enum GlossaryKey: String, CaseIterable {
    case orderType = "order_type"
    case buyingPower = "buying_power"
    case estimatedTotal = "estimated_total"
    case candlestick
    case averageCost = "average_cost"
    case portfolioValue = "portfolio_value"
    case cashAndBuyingPower = "cash_and_buying_power"
    case totalReturn = "total_return"
    case todaysChange = "todays_change"
    case positionGainLoss = "position_gain_loss"
    case diversification
    case startingBalance = "starting_balance"
    case realizedVsUnrealized = "realized_vs_unrealized"
    case fractionalShares = "fractional_shares"
    case volatility
    case equalWeightComparison = "equal_weight_comparison"

    var accessibilityIdentifier: String { "info_\(rawValue)" }
}

/// Live numbers a presenter hands to the glossary so examples can use the user's own figures.
/// Every field is optional: a missing value makes the term fall back to a generic example.
struct GlossaryExampleContext: Equatable {
    var symbol: String?
    var side: TradeSide?
    var cash: Decimal?
    var equity: Decimal?
    var startingCash: Decimal?
    var shares: Decimal?
    var avgCost: Decimal?
    var lastPrice: Decimal?
    var limitPrice: Decimal?
    /// What today's change for the position is measured from: the day's open for shares held
    /// when the day started, blended with the price paid for shares bought today.
    var dayReferencePrice: Decimal?
    /// Total realized from sales. Leave it `nil` when nothing has been sold yet.
    var realizedTotal: Decimal?
    /// A dollar amount the user typed on the Trade sheet, if they're entering one.
    var amount: Decimal?
    /// The account's equal-weight what-if value and how many stocks it's split across.
    var equalWeight: EqualWeightReference?

    static let empty = GlossaryExampleContext()
}

/// One explainer: a short title, a one-line definition, and an example.
struct GlossaryTerm {
    let key: GlossaryKey
    let title: String
    /// Spoken after "What is" in the info button's VoiceOver label, e.g. "What is buying power?".
    let spokenName: String
    let definition: String
    let fallbackExample: String
    private let liveExample: (GlossaryExampleContext) -> String?

    init(
        key: GlossaryKey,
        title: String,
        spokenName: String,
        definition: String,
        fallbackExample: String,
        liveExample: @escaping (GlossaryExampleContext) -> String? = { _ in nil }
    ) {
        self.key = key
        self.title = title
        self.spokenName = spokenName
        self.definition = definition
        self.fallbackExample = fallbackExample
        self.liveExample = liveExample
    }

    var accessibilityLabel: String { "What is \(spokenName)?" }

    /// An example built from live numbers when they're available, otherwise the generic one.
    func example(context: GlossaryExampleContext) -> String {
        liveExample(context) ?? fallbackExample
    }
}

/// Single source of truth for every explainer's copy. Strings live here so they're easy to localize later.
///
/// Copy rules: plain words, one idea per sentence, descriptive only (no advice, no promised returns),
/// and say when something is specific to this simulated practice account.
enum Glossary {

    static func term(_ key: GlossaryKey) -> GlossaryTerm {
        switch key {
        case .orderType:
            return GlossaryTerm(
                key: key,
                title: "Market and limit orders",
                spokenName: "a market or limit order",
                definition: "A market order trades right away at the current price. A limit order waits and only trades at the price you pick or better.",
                fallbackExample: "If a stock is $100.00, a market buy fills at about $100.00 now. A limit buy at $95.00 waits until the price drops to $95.00 or lower.",
                liveExample: orderTypeExample
            )

        case .buyingPower:
            return GlossaryTerm(
                key: key,
                title: "Buying power",
                spokenName: "buying power",
                definition: "The money you can spend on stock right now. In this practice account it's the same as your cash, because there's no borrowing (margin).",
                fallbackExample: "If you have $1,000.00 in cash, your buying power is $1,000.00.",
                liveExample: { context in
                    guard let cash = context.cash else { return nil }
                    return "You have \(Formatters.currency(cash)) you can spend on stock right now."
                }
            )

        case .estimatedTotal:
            return GlossaryTerm(
                key: key,
                title: "Estimated total",
                spokenName: "the estimated total",
                definition: "About how much this order will cost or pay, using the current simulated price. It's an estimate, because prices can move before the order fills.",
                fallbackExample: "5 shares at $100.00 each is an estimated $500.00. If the price moves before the order fills, the final total moves with it.",
                liveExample: estimatedTotalExample
            )

        case .candlestick:
            return GlossaryTerm(
                key: key,
                title: "Candlestick chart",
                spokenName: "a candlestick chart",
                definition: "Each candle shows how the price moved during one stretch of time: where it opened, its high and low, and where it closed.",
                fallbackExample: "A yellow candle closed higher than it opened. An orange candle closed lower. The thin line above and below the body marks the high and low. Touch and hold the chart to see each candle's price."
            )

        case .averageCost:
            return GlossaryTerm(
                key: key,
                title: "Average cost",
                spokenName: "average cost",
                definition: "The average price you paid for each share you own, across all your buys.",
                fallbackExample: "If you buy 1 share at $100.00 and another at $110.00, your average cost is $105.00 per share.",
                liveExample: { context in
                    guard let shares = context.shares, shares > .zero, let avgCost = context.avgCost else { return nil }
                    let heldCost = PortfolioMath.estimatedOrderTotal(shares: shares, price: avgCost)
                    let stock = context.symbol.map { " of \($0)" } ?? ""
                    return "You own \(Formatters.sharesLabel(shares))\(stock) at an average of \(Formatters.currency(avgCost)) each, so the shares you own now cost \(Formatters.currency(heldCost)) in total."
                }
            )

        case .portfolioValue:
            return GlossaryTerm(
                key: key,
                title: "Total portfolio value",
                spokenName: "total portfolio value",
                definition: "Your cash plus what all your shares are worth at today's simulated prices.",
                fallbackExample: "$2,000.00 in cash plus $8,000.00 in shares is a total portfolio value of $10,000.00.",
                liveExample: { context in
                    guard let cash = context.cash, let equity = context.equity else { return nil }
                    let invested = (equity - cash).rounded(scale: 2)
                    return "\(Formatters.currency(cash)) in cash plus \(Formatters.currency(invested)) in shares is \(Formatters.currency(equity))."
                }
            )

        case .cashAndBuyingPower:
            return GlossaryTerm(
                key: key,
                title: "Cash and buying power",
                spokenName: "cash and buying power",
                definition: "Cash is money in your account that isn't in stocks. Buying power is how much you can spend on stock. In this practice account they're always the same, because there's no borrowing (margin).",
                fallbackExample: "If you have $1,000.00 in cash, both rows show $1,000.00.",
                liveExample: { context in
                    guard let cash = context.cash else { return nil }
                    return "Both rows show \(Formatters.currency(cash)) today."
                }
            )

        case .totalReturn:
            return GlossaryTerm(
                key: key,
                title: "Total return",
                spokenName: "total return",
                definition: "How much your whole account is up or down since you started, in dollars and as a percent. For just today's move, see Today's change.",
                fallbackExample: "If you start with $10,000.00 and now have $10,500.00, your total return is +$500.00 (+5.00%).",
                liveExample: totalReturnExample
            )

        case .todaysChange:
            return GlossaryTerm(
                key: key,
                title: "Today's change",
                spokenName: "today's change",
                definition: "How much the shares you own have moved since today's simulated trading day began. Today starts when you open the app or refresh the Watchlist. Shares you bought today count from the price you paid. Cash isn't included. This is different from Total return, which counts everything since you started.",
                fallbackExample: "You own 10 shares that were $100.00 each when today began. At $102.00 now, today's change is +$20.00 (+2.00%). If you buy 5 more at $102.00, those count from $102.00, so they don't add to today's change until the price moves.",
                liveExample: todaysChangeExample
            )

        case .positionGainLoss:
            return GlossaryTerm(
                key: key,
                title: "Gain or loss on a stock",
                spokenName: "the gain or loss on a stock",
                definition: "How much a stock you own is up or down compared with your average cost, the average price you paid per share. It's not locked in until you sell.",
                fallbackExample: "Buy 10 shares at an average cost of $100.00. If the price is now $110.00, you're up $100.00 (+10.00%).",
                liveExample: positionGainLossExample
            )

        case .diversification:
            return GlossaryTerm(
                key: key,
                title: "Diversification",
                spokenName: "diversification",
                definition: "Spreading your money across different kinds of businesses, called sectors. Companies in the same sector often move together, so a spread-out portfolio depends less on any one industry.",
                fallbackExample: "If all your money in stocks is in Technology and tech stocks fall 10%, your stocks fall about 10%. If a third is in Technology and the rest is in other sectors that hold steady, the same drop moves your stocks about 3%."
            )

        case .startingBalance:
            return GlossaryTerm(
                key: key,
                title: "Starting balance",
                spokenName: "the starting balance",
                definition: "The practice money your account began with. Your total return is measured from this amount. Starting over lets you pick a new one.",
                fallbackExample: "If you start with $1,000.00 and your portfolio grows to $1,100.00, your total return is +$100.00 (+10.00%).",
                liveExample: { context in
                    guard let start = context.startingCash, start > .zero else { return nil }
                    return "Your account started with \(Formatters.currency(start)). Every gain or loss in your total return is measured from that amount."
                }
            )

        case .realizedVsUnrealized:
            return GlossaryTerm(
                key: key,
                title: "Realized vs. unrealized",
                spokenName: "realized versus unrealized gain or loss",
                definition: "Realized gain or loss is what you actually made or lost on shares you sold. Unrealized is the gain or loss on shares you still own, and it changes as the price moves.",
                fallbackExample: "Buy 10 shares at $100.00, then sell 4 at $110.00. You've realized a $40.00 gain. If the price stays at $110.00, the 6 shares you still own show a $60.00 unrealized gain, which keeps changing with the price until you sell.",
                liveExample: realizedExample
            )

        case .fractionalShares:
            return GlossaryTerm(
                key: key,
                title: "Fractional shares",
                spokenName: "a fractional share",
                definition: "You don't have to buy a whole share. You can own part of one, and its value moves with the stock price just like a whole share.",
                fallbackExample: "If a stock is $500.00 a share, $50.00 buys 0.1 of a share. If the price rises to $550.00, that part is worth $55.00.",
                liveExample: fractionalSharesExample
            )

        case .volatility:
            return GlossaryTerm(
                key: key,
                title: "Volatility (price swings)",
                spokenName: "volatility",
                definition: "How much a price tends to move up and down. Bigger swings mean bigger possible gains and bigger possible losses. The Calmer, Moderate and Bumpier labels come from this practice market's simulated settings, not real-world data.",
                fallbackExample: "Two stocks both start the day at $100.00. A calmer one might end it near $99.00 or $101.00, while a bumpier one might end it near $97.00 or $103.00."
            )

        case .equalWeightComparison:
            return GlossaryTerm(
                key: key,
                title: "Equal-weight comparison",
                spokenName: "an equal-weight comparison",
                definition: "A what-if that splits your starting balance equally across every stock in the practice market on the day your account started, then holds them without trading. None of it is kept as cash, and fees aren't counted. It uses this practice market's simulated prices, not real-world data. It's a reference point, not advice, and past results in the practice market don't predict future ones.",
                fallbackExample: "With $14,000.00 and 14 stocks, each stock gets $1,000.00. If one started at $100.00, that buys 10 shares, worth $1,100.00 at $110.00. The what-if adds up all 14 stocks the same way.",
                liveExample: equalWeightExample
            )
        }
    }

    static var allTerms: [GlossaryTerm] { GlossaryKey.allCases.map(term) }

    // MARK: - Live examples

    private static func orderTypeExample(_ context: GlossaryExampleContext) -> String? {
        guard let price = context.lastPrice, price > .zero else { return nil }
        let stock = context.symbol ?? "this stock"
        let isSell = context.side == .sell
        let defaultLimit = (price * Decimal(string: isSell ? "1.05" : "0.95")!).rounded(scale: 2)
        let limit = context.limitPrice.flatMap { $0 > .zero ? $0 : nil } ?? defaultLimit
        let verb = isSell ? "sell" : "buy"
        let wait = isSell
            ? "waits until the price rises to \(Formatters.currency(limit)) or higher"
            : "waits until the price drops to \(Formatters.currency(limit)) or lower"
        return "\(stock) is \(Formatters.currency(price)) right now. A market \(verb) fills at about that price. A limit \(verb) at \(Formatters.currency(limit)) \(wait)."
    }

    private static func estimatedTotalExample(_ context: GlossaryExampleContext) -> String? {
        guard let shares = context.shares, shares > .zero else { return nil }
        if let limit = context.limitPrice, limit > .zero {
            let total = PortfolioMath.estimatedOrderTotal(shares: shares, price: limit)
            let bound = context.side == .sell ? "you'll get at least this" : "the order will cost at most this"
            return "\(Formatters.sharesLabel(shares)) at your \(Formatters.currency(limit)) limit is \(Formatters.currency(total)). A limit order only fills at your price or better, so \(bound)."
        }
        guard let price = context.lastPrice, price > .zero else { return nil }
        let total = PortfolioMath.estimatedOrderTotal(shares: shares, price: price)
        return "\(Formatters.sharesLabel(shares)) at \(Formatters.currency(price)) each is an estimated \(Formatters.currency(total)). If the price moves before the order fills, the final total moves with it."
    }

    private static func totalReturnExample(_ context: GlossaryExampleContext) -> String? {
        guard let start = context.startingCash, start > .zero, let equity = context.equity else { return nil }
        let delta = (equity - start).rounded(scale: 2)
        let change = Formatters.signedDeltaAndPercent(delta: delta, percentRatio: delta / start)
        return "You started with \(Formatters.currency(start)) and now have \(Formatters.currency(equity)). That's a total return of \(change)."
    }

    private static func todaysChangeExample(_ context: GlossaryExampleContext) -> String? {
        guard let shares = context.shares, shares > .zero,
              let reference = context.dayReferencePrice, reference > .zero,
              let price = context.lastPrice else { return nil }
        let change = PortfolioMath.positionUnrealizedPnL(shares: shares, avgCost: reference, currentPrice: price)
        let ratio = PortfolioMath.positionUnrealizedPnLPercent(avgCost: reference, currentPrice: price)
        let stock = context.symbol.map { " of \($0)" } ?? ""
        let result = change == .zero
            ? "no change so far today"
            : "\(Formatters.signedDeltaAndPercent(delta: change, percentRatio: ratio)) today"
        return "Today's change for your \(Formatters.sharesLabel(shares))\(stock) is measured from \(Formatters.currency(reference)) a share. At \(Formatters.currency(price)) now, that's \(result)."
    }

    private static func realizedExample(_ context: GlossaryExampleContext) -> String? {
        guard let total = context.realizedTotal?.rounded(scale: 2) else { return nil }
        let result: String
        if total > .zero {
            result = "made \(Formatters.currency(total))"
        } else if total < .zero {
            result = "lost \(Formatters.currency(-total))"
        } else {
            result = "broke even"
        }
        return "From the shares you've sold in this practice account, you \(result) in total. That's realized, so it won't change as prices move. Shares you still own have an unrealized gain or loss that keeps changing."
    }

    private static func fractionalSharesExample(_ context: GlossaryExampleContext) -> String? {
        guard let price = context.lastPrice, price > .zero else { return nil }
        let stock = context.symbol ?? "this stock"
        let amount = context.amount.flatMap { $0 > .zero ? $0 : nil } ?? Decimal(50)
        let shares = PortfolioMath.sharesForAmount(amount, price: price)
        guard shares > .zero else { return nil }
        let portion = shares < 1 ? "\(Formatters.shares(shares)) of a share" : Formatters.sharesLabel(shares)
        return "In this practice account, \(Formatters.currency(amount)) of \(stock) at \(Formatters.currency(price)) is about \(portion). Its value goes up and down with the price."
    }

    private static func equalWeightExample(_ context: GlossaryExampleContext) -> String? {
        guard let start = context.startingCash, start > .zero,
              let reference = context.equalWeight, let equity = context.equity else { return nil }
        let count = reference.symbolCount
        let stocks = "\(count) practice-market \(count == 1 ? "stock" : "stocks")"
        return "Your account started with \(Formatters.currency(start)). Split equally across \(stocks) that day and held, it would be worth \(Formatters.currency(reference.value)) now. Your portfolio is worth \(Formatters.currency(equity))."
    }

    private static func positionGainLossExample(_ context: GlossaryExampleContext) -> String? {
        guard let shares = context.shares, shares > .zero,
              let avgCost = context.avgCost, avgCost > .zero,
              let price = context.lastPrice else { return nil }
        let pnl = PortfolioMath.positionUnrealizedPnL(shares: shares, avgCost: avgCost, currentPrice: price)
        let ratio = PortfolioMath.positionUnrealizedPnLPercent(avgCost: avgCost, currentPrice: price)
        let stock = context.symbol.map { " of \($0)" } ?? ""
        return "You own \(Formatters.sharesLabel(shares))\(stock) at an average cost of \(Formatters.currency(avgCost)). At \(Formatters.currency(price)) each, that's \(Formatters.signedDeltaAndPercent(delta: pnl, percentRatio: ratio)) so far."
    }
}
