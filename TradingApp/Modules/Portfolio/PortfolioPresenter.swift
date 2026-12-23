import Foundation
import RxCocoa
import RxSwift

final class PortfolioPresenter: PortfolioPresenterProtocol {

    weak var view: PortfolioViewProtocol?
    private let interactor: PortfolioInteractorProtocol
    private let router: PortfolioRouterProtocol
    private let disposeBag = DisposeBag()
    /// Most recent snapshot, kept so info taps can build examples from the user's own numbers.
    private var latestSnapshot: PortfolioSnapshotData?
    private let sectorBySymbol: [String: String]

    /// Ticks arrive every 500 ms; the mix is shown at most once a second.
    /// Milliseconds on purpose: RxSwift's throttle rounds the time left in the window to the
    /// interval's own unit, so `.seconds(1)` would let an update through after only ~0.5 s.
    static let allocationThrottle: RxTimeInterval = .milliseconds(1_000)

    init(
        interactor: PortfolioInteractorProtocol,
        router: PortfolioRouterProtocol,
        sectorBySymbol: [String: String] = AllocationCalculator.defaultSectorBySymbol
    ) {
        self.interactor = interactor
        self.router = router
        self.sectorBySymbol = sectorBySymbol
    }

    private lazy var sharedSnapshot: Observable<PortfolioSnapshotData> = {
        interactor.portfolioSnapshot.share(replay: 1, scope: .whileConnected)
    }()

    /// Snapshots can arrive on the simulator queue. The Driver delivers on main (via
    /// `SharingScheduler`), so the cache read by info taps is only ever touched on main.
    private lazy var cachingSnapshotDriver: Driver<PortfolioSnapshotData> = {
        sharedSnapshot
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
            .map { snapshot in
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

                return PortfolioSummaryViewModel(
                    totalValueDecimal: totalEquity,
                    totalValueText: totalText,
                    totalPnLText: pnlText,
                    isPositive: totalPnL >= .zero,
                    cashText: Formatters.currency(snapshot.account.cash),
                    buyingPowerText: Formatters.currency(snapshot.account.cash),
                    equitySeries: equityHistory,
                    accessibilitySummary: "Portfolio total value \(totalText), total return \(pnlText), cash \(Formatters.currency(snapshot.account.cash))"
                )
            }
    }()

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
        sharedSnapshot
            .map { snapshot in
                snapshot.positions.map { position in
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

                    return PortfolioPositionViewModel(
                        symbol: position.symbol,
                        sharesAndCostText: "\(sharesText) · Avg \(avgText)",
                        marketValueText: valueText,
                        pnlText: pnlText,
                        isPositive: pnl >= .zero,
                        accessibilityLabel: "\(position.symbol), \(sharesText), market value \(valueText), P and L \(pnlText)"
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
        sharedSnapshot
            .map { snapshot in
                snapshot.orders.map { order in
                    let total = PortfolioMath.estimatedOrderTotal(shares: order.shares, price: order.price)
                    return PortfolioOrderViewModel(
                        id: order.id,
                        symbol: order.symbol,
                        side: order.side,
                        sideBadgeText: order.side == .buy ? "BUY" : "SELL",
                        detailText: "\(Formatters.sharesLabel(order.shares)) @ \(Formatters.currency(order.price))",
                        totalText: Formatters.currency(total),
                        timestampText: Formatters.dateTime(order.filledAt)
                    )
                }
            }
            .asDriver(onErrorJustReturn: [])
    }()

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

    /// Account-level numbers plus the first position (for the positions header example).
    /// Without a snapshot yet, the empty context makes every term use its generic example.
    private func glossaryContext() -> GlossaryExampleContext {
        guard let snapshot = latestSnapshot else { return .empty }
        let equity = PortfolioMath.totalEquity(
            cash: snapshot.account.cash,
            positions: snapshot.positions,
            quotesBySymbol: snapshot.quotesBySymbol
        )
        let position = snapshot.positions.first
        return GlossaryExampleContext(
            symbol: position?.symbol,
            cash: snapshot.account.cash,
            equity: equity,
            startingCash: snapshot.account.startingCash,
            shares: position?.shares,
            avgCost: position?.avgCost,
            lastPrice: position.map { snapshot.quotesBySymbol[$0.symbol]?.price ?? $0.avgCost }
        )
    }
}
