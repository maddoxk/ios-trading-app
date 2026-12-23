import UIKit

enum PracticeAccountBuilder {
    /// The Practice account sheet, ready to present. Its detent fits the content, so "Hold to
    /// start over" is visible without scrolling; at large text sizes it caps at full height and scrolls.
    static func build(dependencies: AppDependencies) -> UIViewController {
        build(repository: dependencies.portfolioRepository)
    }

    static func build(repository: PortfolioRepositoryProtocol) -> UIViewController {
        let interactor = PracticeAccountInteractor(repository: repository)
        let router = PracticeAccountRouter()
        let presenter = PracticeAccountPresenter(interactor: interactor, router: router)
        let viewController = PracticeAccountViewController(presenter: presenter)
        presenter.view = viewController
        router.viewController = viewController

        viewController.modalPresentationStyle = .pageSheet
        if let sheet = viewController.sheetPresentationController {
            let fitted = UISheetPresentationController.Detent.custom(
                identifier: PracticeAccountViewController.detentIdentifier
            ) { [weak viewController] context in
                let height = viewController?.fittingHeight() ?? context.maximumDetentValue
                return min(height, context.maximumDetentValue)
            }
            sheet.detents = [fitted]
            sheet.prefersGrabberVisible = true
            sheet.prefersEdgeAttachedInCompactHeight = true
            sheet.widthFollowsPreferredContentSizeWhenEdgeAttached = true
        }
        return viewController
    }
}
