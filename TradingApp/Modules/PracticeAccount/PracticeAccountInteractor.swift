import Foundation
import RxSwift

final class PracticeAccountInteractor: PracticeAccountInteractorProtocol {

    private let repository: PortfolioRepositoryProtocol

    init(repository: PortfolioRepositoryProtocol) {
        self.repository = repository
    }

    var account: Observable<AccountSummary> {
        repository.account
    }

    func resetAccount(startingCash: Decimal) -> Single<AccountSummary> {
        repository.resetAccount(startingCash: startingCash)
    }
}
