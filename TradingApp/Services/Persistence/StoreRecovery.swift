import CoreData
import Foundation
import os

/// Why the practice account couldn't be opened or replaced. Shown to nobody: the recovery screen
/// uses plain copy, and the log keeps only the step, domain and code.
struct StoreLoadError: Error {
    enum Step: String {
        /// Opening the store at launch.
        case load
        /// Opening it again from "Try again".
        case retry
        /// Moving the old files aside for a new practice account.
        case move
        /// Opening the new, empty store after the old files were moved aside.
        case startNew
    }

    let step: Step
    let underlying: NSError
}

/// Opens the practice account's store, and recovers when it can't be opened.
///
/// It never deletes or overwrites the user's files. `startNewAccount()` renames the `.sqlite`,
/// `-wal` and `-shm` files in place with an `.unopened-<UTC timestamp>` suffix, and opens a fresh
/// store only if every rename worked. Every attempt uses a new container, since one that failed
/// may not load again.
///
/// Calls run one at a time (the recovery screen is busy while one runs), on any thread.
final class StoreRecovery {

    /// The store and its SQLite sidecars, in the order they're moved aside.
    static let sidecarSuffixes = ["", "-wal", "-shm"]

    let storeURL: URL
    private let loader: PersistenceController.StoreLoader
    private let fileManager: FileManager
    private let now: () -> Date
    /// The last controller that failed to open, so a partly added store is detached before its
    /// files move.
    private var failedController: PersistenceController?

    init(
        storeURL: URL,
        loader: @escaping PersistenceController.StoreLoader = PersistenceController.defaultLoader,
        fileManager: FileManager = .default,
        now: @escaping () -> Date = Date.init
    ) {
        self.storeURL = storeURL
        self.loader = loader
        self.fileManager = fileManager
        self.now = now
    }

    /// Opens the store at launch.
    func open() -> Result<PersistenceController, StoreLoadError> {
        attempt(.load)
    }

    /// Opens the same store again on a fresh container.
    func retry() -> Result<PersistenceController, StoreLoadError> {
        attempt(.retry)
    }

    /// Moves the old files aside, then opens a new, empty store at the same URL. If any file
    /// can't be moved, the ones already moved are put back and no store is created.
    func startNewAccount() -> Result<PersistenceController, StoreLoadError> {
        let suffix = ".unopened-" + Self.timestampFormatter.string(from: now())
        var moved: [(from: URL, to: URL)] = []
        do {
            try failedController?.removeStores()
            for sidecar in Self.sidecarSuffixes {
                let source = URL(fileURLWithPath: storeURL.path + sidecar)
                guard fileManager.fileExists(atPath: source.path) else { continue }
                let destination = URL(fileURLWithPath: source.path + suffix)
                try fileManager.moveItem(at: source, to: destination)
                moved.append((source, destination))
            }
        } catch {
            // Put back what moved, newest first, so the store is never split from its sidecars.
            for move in moved.reversed() {
                try? fileManager.moveItem(at: move.to, to: move.from)
            }
            return .failure(report(.move, error))
        }
        failedController = nil
        Logger.persistence.notice("Moved \(moved.count, privacy: .public) store files aside")
        return attempt(.startNew)
    }

    private func attempt(_ step: StoreLoadError.Step) -> Result<PersistenceController, StoreLoadError> {
        let controller = PersistenceController(storeURL: storeURL, loader: loader)
        if let error = controller.loadError {
            failedController = controller
            return .failure(report(step, error))
        }
        failedController = nil
        return .success(controller)
    }

    private func report(_ step: StoreLoadError.Step, _ error: Error) -> StoreLoadError {
        let nsError = error as NSError
        Logger.persistence.error(
            "Store \(step.rawValue, privacy: .public) failed: \(nsError.domain, privacy: .private) \(nsError.code, privacy: .private)"
        )
        return StoreLoadError(step: step, underlying: nsError)
    }

    /// e.g. "20261223T101500Z".
    static let timestampFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        return formatter
    }()
}
