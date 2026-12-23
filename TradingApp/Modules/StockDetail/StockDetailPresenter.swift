import Foundation
import RxCocoa
import RxRelay
import RxSwift

final class StockDetailPresenter: StockDetailPresenterProtocol {

    weak var view: StockDetailViewProtocol?
    private let interactor: StockDetailInteractorProtocol
    private let router: StockDetailRouterProtocol
    private let symbol: String
    private let throttleScheduler: SchedulerType

    private let selectedRangeRelay = BehaviorRelay<ChartRange>(value: .oneDay)
    private let scrubbedCandleRelay = BehaviorRelay<Candle?>(value: nil)

    /// Latest position and price, kept so info taps can build examples from live numbers.
    private var latestPosition: PositionRecord?
    private var latestPrice: Decimal?

    init(
        symbol: String,
        interactor: StockDetailInteractorProtocol,
        router: StockDetailRouterProtocol,
        throttleScheduler: SchedulerType = MainScheduler.instance
    ) {
        self.symbol = symbol
        self.interactor = interactor
        self.router = router
        self.throttleScheduler = throttleScheduler
    }

    lazy var headerDriver: Driver<StockDetailHeaderViewModel> = {
        Observable.combineLatest(
            interactor.quote,
            scrubbedCandleRelay.asObservable()
        )
        .map { [symbol] quote, scrubbedCandle in
            if let scrubbed = scrubbedCandle {
                let delta = scrubbed.close - quote.openPrice
                let pct = quote.openPrice > .zero ? delta / quote.openPrice : .zero
                return StockDetailHeaderViewModel(
                    symbol: symbol,
                    companyName: quote.ticker.name,
                    sector: quote.ticker.sector,
                    priceDecimal: scrubbed.close,
                    priceText: Formatters.currency(scrubbed.close),
                    deltaText: Formatters.signedDeltaAndPercent(delta: delta, percentRatio: pct),
                    isPositive: delta >= .zero,
                    statusBadgeText: "Scrub · \(Formatters.time(scrubbed.timestamp))",
                    accessibilityPriceLabel: Formatters.accessibilityPrice(
                        name: quote.ticker.name,
                        price: scrubbed.close,
                        changePercentRatio: pct
                    )
                )
            }

            return StockDetailHeaderViewModel(
                symbol: symbol,
                companyName: quote.ticker.name,
                sector: quote.ticker.sector,
                priceDecimal: quote.price,
                priceText: Formatters.currency(quote.price),
                deltaText: Formatters.signedDeltaAndPercent(delta: quote.change, percentRatio: quote.changePercent),
                isPositive: quote.isPositive,
                statusBadgeText: "Simulated · Live",
                accessibilityPriceLabel: Formatters.accessibilityPrice(
                    name: quote.ticker.name,
                    price: quote.price,
                    changePercentRatio: quote.changePercent
                )
            )
        }
        .asDriver(onErrorDriveWith: .empty())
    }()

    lazy var candlesDriver: Driver<[Candle]> = {
        selectedRangeRelay.asObservable()
            .distinctUntilChanged()
            .flatMapLatest { [weak self] range -> Observable<[Candle]> in
                guard let self else { return .just([]) }
                return self.interactor.candles(for: range)
                    .throttle(.milliseconds(100), latest: true, scheduler: self.throttleScheduler)
            }
            .asDriver(onErrorJustReturn: [])
    }()

    lazy var positionSummaryDriver: Driver<StockPositionSummaryViewModel?> = {
        Observable.combineLatest(interactor.position, interactor.quote)
            // Quotes tick on the simulator queue. The Driver delivers on main (via `SharingScheduler`),
            // so cache after it: info taps read these on main.
            .asDriver(onErrorDriveWith: .empty())
            .do(onNext: { [weak self] position, quote in
                self?.latestPosition = position
                self?.latestPrice = quote.price
            })
            .map { position, quote -> StockPositionSummaryViewModel? in
                guard let position, position.shares > .zero else { return nil }
                let marketValue = (position.shares * quote.price).rounded(scale: 2)
                let costBasis = (position.shares * position.avgCost).rounded(scale: 2)
                let pnl = (marketValue - costBasis).rounded(scale: 2)
                let pnlRatio = costBasis > .zero ? pnl / costBasis : .zero
                return StockPositionSummaryViewModel(
                    sharesText: Formatters.shares(position.shares),
                    avgCostText: Formatters.currency(position.avgCost),
                    marketValueText: Formatters.currency(marketValue),
                    totalPnLText: Formatters.signedDeltaAndPercent(delta: pnl, percentRatio: pnlRatio),
                    isPositive: pnl >= .zero
                )
            }
    }()

    lazy var activeAlertsDriver: Driver<[PriceAlertRecord]> = {
        interactor.alerts.asDriver(onErrorJustReturn: [])
    }()

    lazy var canSellDriver: Driver<Bool> = {
        interactor.position
            .map { ($0?.shares ?? .zero) > .zero }
            .distinctUntilChanged()
            .asDriver(onErrorJustReturn: false)
    }()

    lazy var sellHintDriver: Driver<String?> = {
        canSellDriver.map { canSell in
            canSell ? nil : "Own shares of \(self.symbol) to enable selling."
        }
    }()

    lazy var aboutDriver: Driver<StockAboutViewModel?> = {
        // Static catalog data: built once, delivered on main by the Driver.
        Driver.just(interactor.ticker.flatMap(Self.makeAboutViewModel))
    }()

    static func makeAboutViewModel(for ticker: Ticker) -> StockAboutViewModel? {
        guard let description = CompanyProfiles.description(for: ticker.symbol) else { return nil }
        let band = PriceSwingBand.band(forAnnualVolatility: ticker.annualVolatility)
        return StockAboutViewModel(
            title: "About \(ticker.name)",
            description: description,
            bandTitle: band.title,
            bandLevel: band.level,
            explainer: band.explainer,
            accessibilityLabel: band.accessibilityLabel
        )
    }

    func selectRange(_ range: ChartRange) {
        scrubbedCandleRelay.accept(nil)
        selectedRangeRelay.accept(range)
    }

    func scrub(candle: Candle?) {
        scrubbedCandleRelay.accept(candle)
    }

    func didTapBuy() {
        router.presentTradeSheet(symbol: symbol, side: .buy)
    }

    func didTapSell() {
        router.presentTradeSheet(symbol: symbol, side: .sell)
    }

    func didTapAlertButton() {
        router.presentPriceAlertSheet(symbol: symbol)
    }

    func deleteAlert(id: UUID) {
        interactor.deleteAlert(id: id)
    }

    func didTapInfo(_ key: GlossaryKey) {
        let owned = latestPosition.flatMap { $0.shares > .zero ? $0 : nil }
        router.presentGlossary(key, context: GlossaryExampleContext(
            symbol: symbol,
            shares: owned?.shares,
            avgCost: owned?.avgCost,
            lastPrice: latestPrice
        ))
    }
}
