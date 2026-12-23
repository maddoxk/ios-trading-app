import UIKit

final class StockDetailRouter: StockDetailRouterProtocol {

    weak var viewController: UIViewController?
    private let dependencies: AppDependencies

    init(dependencies: AppDependencies) {
        self.dependencies = dependencies
    }

    func presentTradeSheet(symbol: String, side: TradeSide) {
        let tradeVC = TradeBuilder.build(symbol: symbol, side: side, dependencies: dependencies)
        let nav = UINavigationController(rootViewController: tradeVC)
        if let sheet = nav.sheetPresentationController {
            // Open at a detent fitted to the whole order form, confirm button included. Its height
            // varies (Amount mode's estimate, an error, Sell All, the limit row, Dynamic Type), so
            // the trade screen re-fits the detent as it changes. 620pt stays as a floor so short
            // forms open at the same height as before; past the largest detent the form scrolls.
            let tradeForm = UISheetPresentationController.Detent.custom(
                identifier: .init("tradeForm")
            ) { [weak tradeVC] context in
                let fitted = (tradeVC as? SheetFittingHeightProviding)?.fittingSheetHeight() ?? 620
                return min(max(fitted, 620), context.maximumDetentValue)
            }
            sheet.detents = [tradeForm, .large()]
            sheet.selectedDetentIdentifier = tradeForm.identifier
            sheet.prefersGrabberVisible = true
        }
        viewController?.present(nav, animated: true)
    }

    func presentPriceAlertSheet(symbol: String) {
        let dependencies = self.dependencies
        let alertVC = UIStoryboard(name: "StockDetail", bundle: nil)
            .instantiateViewController(identifier: "PriceAlertSheetViewController") { coder in
                PriceAlertSheetViewController(
                    coder: coder,
                    symbol: symbol,
                    marketSimulator: dependencies.marketSimulator,
                    repository: dependencies.portfolioRepository,
                    notificationDeliverer: dependencies.notificationDeliverer
                )
            }
        let nav = UINavigationController(rootViewController: alertVC)
        if let sheet = nav.sheetPresentationController {
            // A .medium() detent is too short for the price summary plus keypad on small phones.
            let alertForm = UISheetPresentationController.Detent.custom(
                identifier: .init("alertForm")
            ) { context in
                min(540, context.maximumDetentValue)
            }
            sheet.detents = [alertForm, .large()]
            sheet.selectedDetentIdentifier = alertForm.identifier
            sheet.prefersGrabberVisible = true
        }
        viewController?.present(nav, animated: true)
    }

    func presentGlossary(_ term: GlossaryKey, context: GlossaryExampleContext) {
        GlossaryRouting.present(term, context: context, from: viewController)
    }
}
