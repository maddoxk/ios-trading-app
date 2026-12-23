import Foundation
import RxCocoa
import RxSwift
import UIKit

struct StockDetailHeaderViewModel: Equatable {
    let symbol: String
    let companyName: String
    let sector: String
    let priceDecimal: Decimal
    let priceText: String
    let deltaText: String
    let isPositive: Bool
    let statusBadgeText: String
    let accessibilityPriceLabel: String
}

struct StockPositionSummaryViewModel: Equatable {
    let sharesText: String
    let avgCostText: String
    let marketValueText: String
    let totalPnLText: String
    let isPositive: Bool
}

/// The "About" card: what the company does and how bumpy its simulated price is.
struct StockAboutViewModel: Equatable {
    let title: String
    let description: String
    let bandTitle: String
    /// Filled meter segments, 1 to 3.
    let bandLevel: Int
    let explainer: String
    let accessibilityLabel: String
}

protocol StockDetailViewProtocol: AnyObject {}

protocol StockDetailInteractorProtocol: AnyObject {
    var ticker: Ticker? { get }
    var quote: Observable<Quote> { get }
    var position: Observable<PositionRecord?> { get }
    var alerts: Observable<[PriceAlertRecord]> { get }
    func candles(for range: ChartRange) -> Observable<[Candle]>
    func deleteAlert(id: UUID)
}

protocol StockDetailPresenterProtocol: AnyObject {
    var headerDriver: Driver<StockDetailHeaderViewModel> { get }
    var candlesDriver: Driver<[Candle]> { get }
    var positionSummaryDriver: Driver<StockPositionSummaryViewModel?> { get }
    var activeAlertsDriver: Driver<[PriceAlertRecord]> { get }
    var canSellDriver: Driver<Bool> { get }
    var sellHintDriver: Driver<String?> { get }
    /// `nil` when the stock has no profile, which hides the card.
    var aboutDriver: Driver<StockAboutViewModel?> { get }

    func selectRange(_ range: ChartRange)
    func scrub(candle: Candle?)
    func didTapBuy()
    func didTapSell()
    func didTapAlertButton()
    func deleteAlert(id: UUID)
    func didTapInfo(_ key: GlossaryKey)
}

protocol StockDetailRouterProtocol: AnyObject {
    func presentTradeSheet(symbol: String, side: TradeSide)
    func presentPriceAlertSheet(symbol: String)
    func presentGlossary(_ term: GlossaryKey, context: GlossaryExampleContext)
}
