import Foundation
import RxSwift

final class TradeInteractor: TradeInteractorProtocol {

    private let symbol: String
    private let marketSimulator: MarketSimulatorProtocol
    private let repository: PortfolioRepositoryProtocol

    init(
        symbol: String,
        marketSimulator: MarketSimulatorProtocol,
        repository: PortfolioRepositoryProtocol
    ) {
        self.symbol = symbol
        self.marketSimulator = marketSimulator
        self.repository = repository
    }

    var quote: Observable<Quote> {
        guard let ticker = marketSimulator.ticker(for: symbol) else { return .empty() }
        return marketSimulator.quote(for: ticker)
    }

    var account: Observable<AccountSummary> {
        repository.account
    }

    var position: Observable<PositionRecord?> {
        repository.positions.map { [symbol] positions in
            positions.first { $0.symbol == symbol }
        }
    }

    func submitOrder(side: TradeSide, shares: Decimal, price: Decimal) -> Single<OrderRecord> {
        let request = TradeRequest(symbol: symbol, side: side, shares: shares, price: price)
        return repository.executeTrade(request)
    }

    func submitLimitOrder(side: TradeSide, shares: Decimal, limitPrice: Decimal) -> Single<LimitOrderRecord> {
        let request = LimitOrderRequest(symbol: symbol, side: side, shares: shares, limitPrice: limitPrice)
        return repository.placeLimitOrder(request)
    }
}
