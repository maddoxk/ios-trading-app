import Foundation
import RxCocoa
import RxSwift
import UIKit

enum PriceDirection: Equatable {
    case up
    case down
    case unchanged
}

struct WatchlistQuoteItem: Equatable {
    let ticker: Ticker
    let quote: Quote
    let sparklineCloses: [Double]
}

struct WatchlistRowViewModel: Equatable {
    let symbol: String
    let name: String
    let priceText: String
    let changePercentText: String
    let isPositive: Bool
    let priceDirection: PriceDirection
    let sparklinePoints: [Double]
    let accessibilityLabel: String
}

struct WatchlistUniverseItem: Equatable {
    let symbol: String
    let name: String
    let sector: String
    let isInWatchlist: Bool
}

protocol WatchlistViewProtocol: AnyObject {
    // View binds directly to presenter drivers via RxCocoa.
}

protocol WatchlistInteractorProtocol: AnyObject {
    var watchlistQuotes: Observable<[WatchlistQuoteItem]> { get }
    var availableUniverse: Observable<[WatchlistUniverseItem]> { get }
    func addTicker(symbol: String)
    func removeTicker(symbol: String)
    func reorderTickers(symbols: [String])
    func resetDay()
}

protocol WatchlistPresenterProtocol: AnyObject {
    var rowsDriver: Driver<[WatchlistRowViewModel]> { get }
    var isEmptyDriver: Driver<Bool> { get }
    var universeItemsDriver: Driver<[WatchlistUniverseItem]> { get }

    func didSelectTicker(symbol: String)
    func didRemoveTicker(symbol: String)
    func didAddTicker(symbol: String)
    func didReorderTickers(symbols: [String])
    func didTapAddButton()
    func didPullToRefresh()
    func updateSearchQuery(_ query: String)
}

protocol WatchlistRouterProtocol: AnyObject {
    func showStockDetail(for symbol: String)
    func presentAddTickerModal(presenter: WatchlistPresenterProtocol)
}
