import Foundation
import RxCocoa
import RxSwift

/// Every string on the "If you'd spread it evenly" card. Descriptive only: it never says which
/// value is ahead or who did better.
enum EqualWeightCopy {
    static let title = "If you'd spread it evenly"
    static let actualLabel = "Your portfolio"
    static let explainer = "What your starting balance would be worth now if it had been split equally across every practice-market stock on the day this account started."
    /// Accounts created before start prices were saved. Never backfilled with today's prices,
    /// which would misstate the reference.
    static let noStartPrices = "This account started before start-day prices were saved, so there's nothing to compare yet. The comparison starts with your next practice account."
    /// Start prices exist, but none of those stocks has a current price to value them at.
    static let noCurrentPrices = "There are no current practice-market prices to compare with right now."

    /// "Spread across all 14 stocks" when every recorded stock is used; "Spread across 13 stocks"
    /// when one had no usable price, so the label never claims "all" for a partial split.
    static func referenceLabel(symbolCount: Int, recordedCount: Int) -> String {
        if symbolCount == recordedCount, symbolCount > 1 {
            return "Spread across all \(symbolCount) stocks"
        }
        return "Spread across \(symbolCount) \(symbolCount == 1 ? "stock" : "stocks")"
    }
}

final class PortfolioPresenter: PortfolioPresenterProtocol {

    weak var view: PortfolioViewProtocol?
    private let interactor: PortfolioInteractorProtocol
    private let router: PortfolioRouterProtocol
    private let disposeBag = DisposeBag()
    /// Most recent snapshot, kept so info taps can build examples from the user's own numbers.
    private var latestSnapshot: AnalyzedSnapshot?
    private let sectorBySymbol: [String: String]
    private let realizedCalculator: ([OrderRecord]) -> RealizedGains
    private let dayReferenceCalculator: DayReferenceCalculator

    typealias DayReferenceCalculator = (
        _ positions: [PositionRecord],
        _ orders: [OrderRecord],
        _ dayStartedAt: Date,
        _ openPrices: [String: Decimal]
    ) -> [String: Decimal]

    /// Ticks arrive every 500 ms; the mix is shown at most once a second.
    /// Milliseconds on purpose: RxSwift's throttle rounds the time left in the window to the
    /// interval's own unit, so `.seconds(1)` would let an update through after only ~0.5 s.
    static let allocationThrottle: RxTimeInterval = .milliseconds(1_000)

    init(
        interactor: PortfolioInteractorProtocol,
        router: PortfolioRouterProtocol,
        sectorBySymbol: [String: String] = AllocationCalculator.defaultSectorBySymbol,
        realizedCalculator: @escaping ([OrderRecord]) -> RealizedGains = RealizedGainsCalculator.calculate,
        dayReferenceCalculator: @escaping DayReferenceCalculator = DayChangeCalculator.referencePrices
    ) {
        self.interactor = interactor
        self.router = router
        self.sectorBySymbol = sectorBySymbol
        self.realizedCalculator = realizedCalculator
        self.dayReferenceCalculator = dayReferenceCalculator
    }

    /// A snapshot plus what its order ledger has realized and how the holdings moved today,
    /// shared by the summary, positions and order history (pure, so it can run on the simulator queue).
    private struct AnalyzedSnapshot {
        let snapshot: PortfolioSnapshotData
        let realized: RealizedGains
        /// Today's open for each held symbol, part of the key for `dayReferences`.
        let dayOpens: [String: Decimal]
        let dayReferences: [String: Decimal]
        let dayChange: PortfolioDayChange
    }

    private lazy var sharedAnalyzedSnapshot: Observable<AnalyzedSnapshot> = {
        let realizedCalculator = realizedCalculator
        let dayReferenceCalculator = dayReferenceCalculator
        // The ledger only changes when a trade fills, so price ticks reuse the last replay. The
        // cached result travels with the snapshot it came from, so a snapshot can never be paired
        // with another ledger's totals. `scan` keeps that state per subscription.
        return interactor.portfolioSnapshot
            .scan(nil) { (previous: AnalyzedSnapshot?, snapshot) in
                let realized = previous.flatMap { $0.snapshot.orders == snapshot.orders ? $0.realized : nil }
                    ?? realizedCalculator(snapshot.orders)

                // Today's reference prices don't depend on the live price, so a tick reuses them.
                // They're replayed again only when a fill, the holdings or the day (and so its
                // opens) change. The per-tick work below is O(positions).
                var opens: [String: Decimal] = [:]
                var prices: [String: Decimal] = [:]
                for position in snapshot.positions {
                    guard let quote = snapshot.quotesBySymbol[position.symbol] else { continue }
                    opens[position.symbol] = quote.openPrice
                    prices[position.symbol] = quote.price
                }
                let references = previous.flatMap { previous in
                    previous.snapshot.dayStartedAt == snapshot.dayStartedAt
                        && previous.dayOpens == opens
                        && previous.snapshot.positions == snapshot.positions
                        && previous.snapshot.orders == snapshot.orders
                        ? previous.dayReferences : nil
                } ?? dayReferenceCalculator(snapshot.positions, snapshot.orders, snapshot.dayStartedAt, opens)

                return AnalyzedSnapshot(
                    snapshot: snapshot,
                    realized: realized,
                    dayOpens: opens,
                    dayReferences: references,
                    dayChange: DayChangeCalculator.change(
                        positions: snapshot.positions,
                        referencePrices: references,
                        prices: prices
                    )
                )
            }
            .compactMap { $0 }
            .share(replay: 1, scope: .whileConnected)
    }()

    private lazy var sharedSnapshot: Observable<PortfolioSnapshotData> = {
        sharedAnalyzedSnapshot.map(\.snapshot)
    }()

    /// Snapshots can arrive on the simulator queue. The Driver delivers on main (via
    /// `SharingScheduler`), so the cache read by info taps is only ever touched on main.
    private lazy var cachingSnapshotDriver: Driver<AnalyzedSnapshot> = {
        sharedAnalyzedSnapshot
            .asDriver(onErrorDriveWith: .empty())
            .do(onNext: { [weak self] in self?.latestSnapshot = $0 })
    }()

    /// Points kept in the in-memory equity curve.
    static let equityHistoryLimit = 90

    lazy var summaryDriver: Driver<PortfolioSummaryViewModel> = {
        // Only touched inside this Driver's `map`, which runs on main.
        var equityHistory: [Double] = []
        // The account the history belongs to. A reset gives the account a new `createdAt`
        // (and usually a new starting cash), so the old curve is dropped instead of drawing
        // a cliff from the old total to the new one.
        var historyAccount: (createdAt: Date, startingCash: Decimal)?

        return cachingSnapshotDriver
            .map { analyzed in
                let snapshot = analyzed.snapshot
                let account = snapshot.account
                if let historyAccount,
                   historyAccount.createdAt != account.createdAt || historyAccount.startingCash != account.startingCash {
                    equityHistory.removeAll()
                }
                historyAccount = (account.createdAt, account.startingCash)

                let totalEquity = PortfolioMath.totalEquity(
                    cash: snapshot.account.cash,
                    positions: snapshot.positions,
                    quotesBySymbol: snapshot.quotesBySymbol
                )
                let totalPnL = (totalEquity - snapshot.account.startingCash).rounded(scale: 2)
                let pnlRatio = snapshot.account.startingCash > .zero
                    ? totalPnL / snapshot.account.startingCash
                    : .zero

                if equityHistory.isEmpty {
                    equityHistory.append(snapshot.account.startingCash.doubleValue)
                }
                let latestValue = totalEquity.doubleValue
                if equityHistory.last != latestValue || equityHistory.count < 2 {
                    equityHistory.append(latestValue)
                }
                if equityHistory.count > Self.equityHistoryLimit {
                    equityHistory.removeFirst(equityHistory.count - Self.equityHistoryLimit)
                }

                let totalText = Formatters.currency(totalEquity)
                let pnlText = Formatters.signedDeltaAndPercent(delta: totalPnL, percentRatio: pnlRatio)
                // Hidden with no holdings, so the line never reads "$0.00" for an all-cash account.
                let today = analyzed.dayChange
                let holdsShares = !today.positionsBySymbol.isEmpty

                return PortfolioSummaryViewModel(
                    totalValueDecimal: totalEquity,
                    totalValueText: totalText,
                    totalPnLText: pnlText,
                    totalReturnAccessibilityLabel: "Total return, \(Self.spokenChange(amount: totalPnL, percent: pnlRatio))",
                    isPositive: totalPnL >= .zero,
                    cashText: Formatters.currency(snapshot.account.cash),
                    buyingPowerText: Formatters.currency(snapshot.account.cash),
                    equitySeries: equityHistory,
                    accessibilitySummary: "Portfolio total value \(totalText), total return \(pnlText), cash \(Formatters.currency(snapshot.account.cash))",
                    realizedText: Self.realizedSummaryText(analyzed.realized),
                    realizedAccessibilityLabel: Self.realizedSummaryAccessibilityLabel(analyzed.realized),
                    todayText: holdsShares ? Self.todayChangeText(amount: today.total, percent: today.percent) : nil,
                    todayTone: Self.realizedTone(today.total),
                    todayAccessibilityLabel: holdsShares
                        ? "Today, \(Self.spokenChange(amount: today.total, percent: today.percent))"
                        : nil
                )
            }
    }()

    /// Same snapshots as `summaryDriver`, so "Your portfolio" always matches the total above it.
    lazy var equalWeightDriver: Driver<EqualWeightComparisonViewModel> = {
        cachingSnapshotDriver
            .map { Self.equalWeightViewModel(for: $0.snapshot) }
            .distinctUntilChanged()
    }()

    static func equalWeightViewModel(for snapshot: PortfolioSnapshotData) -> EqualWeightComparisonViewModel {
        let title = EqualWeightCopy.title
        guard !snapshot.startPrices.isEmpty else {
            return EqualWeightComparisonViewModel(
                values: nil,
                message: EqualWeightCopy.noStartPrices,
                accessibilityLabel: "\(title). \(EqualWeightCopy.noStartPrices)"
            )
        }
        guard let reference = equalWeightReference(for: snapshot) else {
            return EqualWeightComparisonViewModel(
                values: nil,
                message: EqualWeightCopy.noCurrentPrices,
                accessibilityLabel: "\(title). \(EqualWeightCopy.noCurrentPrices)"
            )
        }
        let actual = PortfolioMath.totalEquity(
            cash: snapshot.account.cash,
            positions: snapshot.positions,
            quotesBySymbol: snapshot.quotesBySymbol
        )
        let referenceLabel = EqualWeightCopy.referenceLabel(
            symbolCount: reference.symbolCount,
            recordedCount: snapshot.startPrices.count
        )
        return EqualWeightComparisonViewModel(
            values: EqualWeightComparisonViewModel.Values(
                actualText: Formatters.currency(actual),
                referenceLabel: referenceLabel,
                referenceText: Formatters.currency(reference.value)
            ),
            message: EqualWeightCopy.explainer,
            accessibilityLabel: "\(title). \(EqualWeightCopy.actualLabel), \(Formatters.spokenCurrency(actual)). "
                + "\(referenceLabel), \(Formatters.spokenCurrency(reference.value)). \(EqualWeightCopy.explainer)"
        )
    }

    private static func equalWeightReference(for snapshot: PortfolioSnapshotData) -> EqualWeightReference? {
        EqualWeightCalculator.reference(
            startingCash: snapshot.account.startingCash,
            startPrices: snapshot.startPrices,
            currentPrices: snapshot.quotesBySymbol.mapValues(\.price)
        )
    }

    /// Pure mapping runs wherever the snapshot arrives (no presenter state is touched), then the
    /// Driver hops to main, throttles (`latest: true`, so the final tick is never lost) and drops repeats.
    lazy var allocationDriver: Driver<PortfolioAllocationViewModel> = {
        let sectorBySymbol = sectorBySymbol
        return sharedSnapshot
            .map { snapshot in
                Self.allocationViewModel(
                    slices: AllocationCalculator.slices(
                        cash: snapshot.account.cash,
                        positions: snapshot.positions,
                        quotesBySymbol: snapshot.quotesBySymbol,
                        sectorBySymbol: sectorBySymbol
                    )
                )
            }
            .asDriver(onErrorDriveWith: .empty())
            .throttle(Self.allocationThrottle, latest: true)
            .distinctUntilChanged()
    }()

    static func allocationViewModel(slices: [AllocationSlice]) -> PortfolioAllocationViewModel {
        var spokenSlices: [String] = []
        let rows = slices.map { slice -> PortfolioAllocationSliceViewModel in
            let percent = NSDecimalNumber(decimal: slice.percent).intValue
            // Rounding can show a real but tiny holding as 0%; say "<1%" instead.
            let isTiny = percent == 0 && slice.value > .zero
            let spokenPercent = isTiny ? "less than 1 percent" : "\(percent) percent"
            let valueText = Formatters.currency(slice.value)
            spokenSlices.append("\(slice.name) \(spokenPercent)")
            return PortfolioAllocationSliceViewModel(
                name: slice.name,
                swatch: swatch(for: slice),
                percent: percent,
                percentText: isTiny ? "<1%" : "\(percent)%",
                valueText: valueText,
                accessibilityLabel: "\(slice.name), \(spokenPercent), \(valueText)"
            )
        }
        return PortfolioAllocationViewModel(
            slices: rows,
            insightText: AllocationInsight.evaluate(slices).message,
            barAccessibilityValue: spokenSlices.joined(separator: ", ")
        )
    }

    /// Each sector keeps the same color as prices move, so the bar never reshuffles its palette.
    static func swatch(for slice: AllocationSlice) -> AllocationSwatch {
        if slice.isCash { return .viz5 }
        switch slice.name {
        case "Technology": return .viz3
        case "Semiconductors": return .viz4
        case "Consumer": return .viz1
        case "Communication": return .viz2
        case "Automotive": return .viz6
        case "Media": return .viz8
        case "Financials": return .viz9
        default: return .viz7
        }
    }

    lazy var positionsDriver: Driver<[PortfolioPositionViewModel]> = {
        sharedAnalyzedSnapshot
            .map { analyzed in
                let snapshot = analyzed.snapshot
                return snapshot.positions.map { position in
                    let quote = snapshot.quotesBySymbol[position.symbol]
                    let currentPrice = quote?.price ?? position.avgCost
                    let marketValue = PortfolioMath.positionMarketValue(
                        shares: position.shares,
                        currentPrice: currentPrice
                    )
                    let pnl = PortfolioMath.positionUnrealizedPnL(
                        shares: position.shares,
                        avgCost: position.avgCost,
                        currentPrice: currentPrice
                    )
                    let pnlRatio = PortfolioMath.positionUnrealizedPnLPercent(
                        avgCost: position.avgCost,
                        currentPrice: currentPrice
                    )

                    let sharesText = Formatters.sharesLabel(position.shares)
                    let avgText = Formatters.currency(position.avgCost)
                    let valueText = Formatters.currency(marketValue)
                    let pnlText = Formatters.signedDeltaAndPercent(delta: pnl, percentRatio: pnlRatio)
                    let today = analyzed.dayChange.positionsBySymbol[position.symbol]

                    var spoken = "\(position.symbol), \(sharesText), market value \(valueText)."
                    if let today {
                        spoken += " Today, \(Self.spokenChange(amount: today.amount, percent: today.percent))."
                    }
                    spoken += " Since you bought, \(Self.spokenChange(amount: pnl, percent: pnlRatio))."

                    return PortfolioPositionViewModel(
                        symbol: position.symbol,
                        sharesAndCostText: "\(sharesText) · Avg \(avgText)",
                        marketValueText: valueText,
                        pnlText: pnlText,
                        isPositive: pnl >= .zero,
                        todayText: today.map { Self.todayChangeText(amount: $0.amount, percent: $0.percent) },
                        todayTone: Self.realizedTone(today?.amount ?? .zero),
                        accessibilityLabel: spoken
                    )
                }
            }
            .asDriver(onErrorJustReturn: [])
    }()

    lazy var pendingOrdersDriver: Driver<[PortfolioPendingOrderViewModel]> = {
        sharedSnapshot
            .map { snapshot in
                snapshot.limitOrders
                    .filter { $0.status == .pending }
                    .map { order in
                        PortfolioPendingOrderViewModel(
                            id: order.id,
                            symbol: order.symbol,
                            side: order.side,
                            sideBadgeText: order.side == .buy ? "BUY LMT" : "SELL LMT",
                            detailText: "\(Formatters.sharesLabel(order.shares)) @ \(Formatters.currency(order.limitPrice))",
                            limitPriceText: Formatters.currency(
                                PortfolioMath.estimatedOrderTotal(shares: order.shares, price: order.limitPrice)
                            )
                        )
                    }
            }
            .asDriver(onErrorJustReturn: [])
    }()

    lazy var alertsDriver: Driver<[PortfolioAlertViewModel]> = {
        sharedSnapshot
            .map { snapshot in
                snapshot.priceAlerts.map { alert in
                    PortfolioAlertViewModel(
                        id: alert.id,
                        symbol: alert.symbol,
                        directionText: alert.direction.label.uppercased(),
                        targetPriceText: Formatters.currency(alert.targetPrice),
                        isActive: alert.isActive,
                        statusText: alert.isActive ? "Active" : "Triggered"
                    )
                }
            }
            .asDriver(onErrorJustReturn: [])
    }()

    lazy var ordersDriver: Driver<[PortfolioOrderViewModel]> = {
        sharedAnalyzedSnapshot
            .map { analyzed in
                analyzed.snapshot.orders.map { order in
                    Self.orderViewModel(order, sale: analyzed.realized.salesByOrderId[order.id])
                }
            }
            .asDriver(onErrorJustReturn: [])
    }()

    // MARK: - Realized gain/loss copy

    static func orderViewModel(_ order: OrderRecord, sale: RealizedSale?) -> PortfolioOrderViewModel {
        let total = Formatters.currency(PortfolioMath.estimatedOrderTotal(shares: order.shares, price: order.price))
        let price = Formatters.currency(order.price)
        let shares = Formatters.sharesLabel(order.shares)
        let timestamp = Formatters.dateTime(order.filledAt)
        let verb = order.side == .buy ? "Bought" : "Sold"
        var spoken = "\(verb) \(shares) of \(order.symbol) at \(price) each, \(total) total."

        let tone = sale.map { realizedTone($0.realizedAmount) }
        var realizedText: String?
        if let sale, let tone {
            let amount = Formatters.currency(abs(sale.realizedAmount))
            let percent = Formatters.percent(sale.realizedPercent)
            let spokenPercent = abs((sale.realizedPercent * 100).rounded(scale: 2)).doubleValue
            switch tone {
            case .gain:
                realizedText = "Made \(amount) (\(percent))"
                spoken += String(format: " Made %@, up %.2f percent.", amount, spokenPercent)
            case .loss:
                realizedText = "Lost \(amount) (\(percent))"
                spoken += String(format: " Lost %@, down %.2f percent.", amount, spokenPercent)
            case .even:
                realizedText = "Broke even"
                spoken += " Broke even."
            }
        }

        return PortfolioOrderViewModel(
            id: order.id,
            symbol: order.symbol,
            side: order.side,
            sideBadgeText: order.side == .buy ? "BUY" : "SELL",
            detailText: "\(shares) @ \(price)",
            totalText: total,
            timestampText: timestamp,
            realizedText: realizedText,
            realizedTone: tone,
            accessibilityLabel: "\(spoken) \(timestamp)"
        )
    }

    /// Judged on the cent-rounded amount, so a $0.00 result reads "Broke even", never "Made $0.00".
    static func realizedTone(_ amount: Decimal) -> ChangeTone {
        let cents = amount.rounded(scale: 2)
        if cents > .zero { return .gain }
        if cents < .zero { return .loss }
        return .even
    }

    /// A word joiner (U+2060) after the sign keeps "-$5.10" together when the line wraps at
    /// large text sizes. It's invisible, and VoiceOver reads `realizedSummaryAccessibilityLabel`.
    static func realizedSummaryText(_ realized: RealizedGains) -> String {
        let amount = Formatters.signedCurrency(realized.total)
        let glued = amount.first.map { "+-".contains($0) } == true
            ? "\(amount.prefix(1))\u{2060}\(amount.dropFirst())"
            : amount
        return "Realized from sales: \(glued)"
    }

    static func realizedSummaryAccessibilityLabel(_ realized: RealizedGains) -> String {
        guard !realized.salesByOrderId.isEmpty else { return "Realized from sales, $0.00, no sales yet" }
        switch realizedTone(realized.total) {
        case .gain: return "Realized from sales, made \(Formatters.currency(realized.total.rounded(scale: 2)))"
        case .loss: return "Realized from sales, lost \(Formatters.currency(-realized.total.rounded(scale: 2)))"
        case .even: return "Realized from sales, broke even"
        }
    }

    // MARK: - Today's change copy

    /// "Up $12.34 (+0.52%)", "Down $3.10 (-0.13%)" or "No change", judged on the cent-rounded amount.
    static func todayChangeText(amount: Decimal, percent: Decimal) -> String {
        switch realizedTone(amount) {
        case .gain: return "Up \(Formatters.currency(amount.rounded(scale: 2))) (\(Formatters.percent(percent)))"
        case .loss: return "Down \(Formatters.currency(-amount.rounded(scale: 2))) (\(Formatters.percent(percent)))"
        case .even: return "No change"
        }
    }

    /// A change in words for VoiceOver, never a bare "+" or "-": "up $2.40, 1.20 percent",
    /// "down $3.10, 0.13 percent" or "no change".
    static func spokenChange(amount: Decimal, percent: Decimal) -> String {
        let spokenPercent = String(format: "%.2f percent", abs((percent * 100).rounded(scale: 2)).doubleValue)
        switch realizedTone(amount) {
        case .gain: return "up \(Formatters.currency(amount.rounded(scale: 2))), \(spokenPercent)"
        case .loss: return "down \(Formatters.currency(-amount.rounded(scale: 2))), \(spokenPercent)"
        case .even: return "no change"
        }
    }

    func didSelectPosition(symbol: String) {
        router.showStockDetail(for: symbol)
    }

    func didTapBrowseWatchlist() {
        router.switchToWatchlistTab()
    }

    func cancelLimitOrder(id: UUID) {
        interactor.cancelLimitOrder(id: id)
            .subscribe()
            .disposed(by: disposeBag)
    }

    func deletePriceAlert(id: UUID) {
        interactor.deletePriceAlert(id: id)
    }

    func didTapInfo(_ key: GlossaryKey) {
        router.presentGlossary(key, context: glossaryContext())
    }

    func didTapPracticeAccount() {
        router.presentPracticeAccount()
    }

    /// Account-level numbers plus the largest holding by value, the most representative one for
    /// the per-stock examples (ties keep the first). Without a snapshot yet, the empty context
    /// makes every term use its generic example.
    private func glossaryContext() -> GlossaryExampleContext {
        guard let analyzed = latestSnapshot else { return .empty }
        let snapshot = analyzed.snapshot
        let equity = PortfolioMath.totalEquity(
            cash: snapshot.account.cash,
            positions: snapshot.positions,
            quotesBySymbol: snapshot.quotesBySymbol
        )
        func value(_ position: PositionRecord) -> Decimal {
            position.shares * (snapshot.quotesBySymbol[position.symbol]?.price ?? position.avgCost)
        }
        let position = snapshot.positions.reduce(nil) { (largest: PositionRecord?, next) in
            guard let largest else { return next }
            return value(next) > value(largest) ? next : largest
        }
        return GlossaryExampleContext(
            symbol: position?.symbol,
            cash: snapshot.account.cash,
            equity: equity,
            startingCash: snapshot.account.startingCash,
            shares: position?.shares,
            avgCost: position?.avgCost,
            lastPrice: position.map { snapshot.quotesBySymbol[$0.symbol]?.price ?? $0.avgCost },
            dayReferencePrice: position.flatMap { analyzed.dayReferences[$0.symbol] },
            realizedTotal: analyzed.realized.salesByOrderId.isEmpty ? nil : analyzed.realized.total,
            equalWeight: Self.equalWeightReference(for: snapshot)
        )
    }
}
