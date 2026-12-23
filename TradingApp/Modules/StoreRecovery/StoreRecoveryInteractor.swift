import Foundation
import RxSwift

final class StoreRecoveryInteractor: StoreRecoveryInteractorProtocol {

    private let recovery: StoreRecovery
    /// Where the store is opened, so the busy state can draw while it runs.
    private let workScheduler: SchedulerType

    init(
        recovery: StoreRecovery,
        workScheduler: SchedulerType = ConcurrentDispatchQueueScheduler(qos: .userInitiated)
    ) {
        self.recovery = recovery
        self.workScheduler = workScheduler
    }

    var isLockedOut: Bool {
        recovery.isLockedOut
    }

    func retry() -> Single<PersistenceController> {
        run { $0.retry() }
    }

    func startNewAccount() -> Single<PersistenceController> {
        run { $0.startNewAccount() }
    }

    private func run(_ body: @escaping (StoreRecovery) -> Result<PersistenceController, StoreLoadError>) -> Single<PersistenceController> {
        let recovery = recovery
        return Single.deferred { Single.just(try body(recovery).get()) }
            .subscribe(on: workScheduler)
    }
}
