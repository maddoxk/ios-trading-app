import Foundation
import RxCocoa
import RxRelay
import RxSwift

final class WatchlistPresenter: WatchlistPresenterProtocol {

    weak var view: WatchlistViewProtocol?
    private let interactor: WatchlistInteractorProtocol
    private let router: WatchlistRouterProtocol
    private let searchQueryRelay = BehaviorRelay<String>(value: "")

    init(
        interactor: WatchlistInteractorProtocol,
        router: WatchlistRouterProtocol
    ) {
        self.interactor = interactor
        self.router = router
    }

    lazy var rowsDriver: Driver<[WatchlistRowViewModel]> = {
        var previousPrices: [String: Decimal] = [:]

        return interactor.watchlistQuotes
            .map { items in
                var currentSymbols = Set<String>()
                let rows = items.map { item -> WatchlistRowViewModel in
                    let symbol = item.ticker.symbol
                    currentSymbols.insert(symbol)

                    let prev = previousPrices[symbol]
                    let direction: PriceDirection
                    if let prev {
                        if item.quote.price > prev {
                            direction = .up
                        } else if item.quote.price < prev {
                            direction = .down
                        } else {
                            direction = .unchanged
                        }
                    } else {
                        direction = .unchanged
                    }
                    previousPrices[symbol] = item.quote.price

                    return WatchlistRowViewModel(
                        symbol: symbol,
                        name: item.ticker.name,
                        priceText: Formatters.currency(item.quote.price),
                        changePercentText: Formatters.percent(item.quote.changePercent),
                        isPositive: item.quote.isPositive,
                        priceDirection: direction,
                        sparklinePoints: item.sparklineCloses,
                        accessibilityLabel: Formatters.accessibilityPrice(
                            name: item.ticker.name,
                            price: item.quote.price,
                            changePercentRatio: item.quote.changePercent
                        )
                    )
                }

                // Clear stale symbols removed from watchlist so re-adding starts cleanly.
                previousPrices = previousPrices.filter { currentSymbols.contains($0.key) }
                return rows
            }
            .asDriver(onErrorJustReturn: [])
    }()

    lazy var isEmptyDriver: Driver<Bool> = {
        rowsDriver.map(\.isEmpty).distinctUntilChanged()
    }()

    lazy var universeItemsDriver: Driver<[WatchlistUniverseItem]> = {
        Observable.combineLatest(
            interactor.availableUniverse,
            searchQueryRelay.asObservable()
        )
        .map { items, query in
            let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return items }
            return items.filter {
                $0.symbol.localizedCaseInsensitiveContains(trimmed)
                || $0.name.localizedCaseInsensitiveContains(trimmed)
                || $0.sector.localizedCaseInsensitiveContains(trimmed)
            }
        }
        .asDriver(onErrorJustReturn: [])
    }()

    func didSelectTicker(symbol: String) {
        router.showStockDetail(for: symbol)
    }

    func didRemoveTicker(symbol: String) {
        interactor.removeTicker(symbol: symbol)
    }

    func didAddTicker(symbol: String) {
        interactor.addTicker(symbol: symbol)
    }

    func didReorderTickers(symbols: [String]) {
        interactor.reorderTickers(symbols: symbols)
    }

    func didTapAddButton() {
        router.presentAddTickerModal(presenter: self)
    }

    func didPullToRefresh() {
        interactor.resetDay()
    }

    func updateSearchQuery(_ query: String) {
        searchQueryRelay.accept(query)
    }
}
