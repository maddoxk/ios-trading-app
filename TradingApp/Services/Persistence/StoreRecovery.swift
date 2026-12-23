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
        /// Opening the new, empty store after the old files were moved aside. The old files were
        /// put back, so the state is as it was before.
        case startNew
        /// Putting files back failed, so the store and its sidecars may no longer be together.
        case restore
        /// Refused: an earlier restore failed, so the original location is never opened again.
        case lockedOut
    }

    let step: Step
    let underlying: NSError

    /// The files couldn't be put back safely, and nothing will open or move them.
    var isLockedOut: Bool { step == .restore || step == .lockedOut }
}

/// Opens the practice account's store, and recovers when it can't be opened.
///
/// It never deletes or overwrites the user's files. `startNewAccount()` renames the `.sqlite`,
/// `-wal` and `-shm` files in place with an `.unopened-<UTC timestamp>` suffix, and opens a fresh
/// store only if every rename worked. If any rename fails, or the fresh store then fails to open,
/// everything is put back as it was. Every attempt uses a new container, since one that failed
/// may not load again.
///
/// If putting files back ever fails, the store could be opened without its write-ahead log, so
/// a marker file is left beside it and every later call (in this launch and the next) refuses to
/// touch the original location.
///
/// Calls run one at a time (the recovery screen is busy while one runs), on any thread.
final class StoreRecovery {

    /// The store and its SQLite sidecars, in the order they're moved aside.
    static let sidecarSuffixes = ["", "-wal", "-shm"]
    /// Beside the store after a failed restore. Its presence locks recovery out.
    static let lockoutSuffix = ".restore-failed"

    let storeURL: URL
    private let loader: PersistenceController.StoreLoader
    private let fileManager: FileManager
    private let now: () -> Date
    /// The last controller that failed to open, so a partly added store is detached before its
    /// files move.
    private var failedController: PersistenceController?
    /// Set with the marker, so this launch still refuses if the marker couldn't be written.
    private var lockedOutThisLaunch = false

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

    /// True once files couldn't be put back safely, in this launch or an earlier one.
    var isLockedOut: Bool {
        lockedOutThisLaunch || fileManager.fileExists(atPath: storeURL.path + Self.lockoutSuffix)
    }

    /// Opens the store at launch.
    func open() -> Result<PersistenceController, StoreLoadError> {
        attempt(.load)
    }

    /// Opens the same store again on a fresh container.
    func retry() -> Result<PersistenceController, StoreLoadError> {
        attempt(.retry)
    }

    /// Moves the old files aside, then opens a new, empty store at the same URL. If a file can't
    /// be moved, or the new store doesn't open, the old files are put back and no store is kept.
    func startNewAccount() -> Result<PersistenceController, StoreLoadError> {
        if let refusal = lockoutRefusal() { return .failure(refusal) }
        // An in-memory store has no files to move.
        guard storeURL.path != "/dev/null" else { return attempt(.startNew) }

        let stamp = Self.timestampFormatter.string(from: now())
        let moved: [Move]
        do {
            try failedController?.removeStores()
            failedController = nil
            moved = try moveStoreFiles(suffix: ".unopened-" + stamp)
        } catch let error as MoveFailure {
            return .failure(restore(error.moved, after: report(.move, error.underlying)))
        } catch {
            return .failure(report(.move, error))
        }
        Logger.persistence.notice("Moved \(moved.count, privacy: .public) store files aside")

        let result = attempt(.startNew)
        guard case .failure(let error) = result else { return result }

        // The new store didn't open: keep whatever it wrote (aside, never deleted), then put the
        // old files back so "Try again" opens the user's account, not an empty one.
        do {
            try failedController?.removeStores()
            failedController = nil
            _ = try moveStoreFiles(suffix: ".failed-new-" + stamp)
        } catch {
            return .failure(lockOut(report(.restore, (error as? MoveFailure)?.underlying ?? error)))
        }
        return .failure(restore(moved, after: error))
    }

    // MARK: - Moving files

    private struct Move {
        let from: URL
        let to: URL
    }

    /// A move that failed, with the moves before it that succeeded.
    private struct MoveFailure: Error {
        let underlying: Error
        let moved: [Move]
    }

    /// Renames every store file that exists, store first. Never overwrites: `moveItem` fails if
    /// the destination exists.
    private func moveStoreFiles(suffix: String) throws -> [Move] {
        var moved: [Move] = []
        for sidecar in Self.sidecarSuffixes {
            let source = URL(fileURLWithPath: storeURL.path + sidecar)
            guard fileManager.fileExists(atPath: source.path) else { continue }
            let move = Move(from: source, to: URL(fileURLWithPath: source.path + suffix))
            do {
                try fileManager.moveItem(at: move.from, to: move.to)
            } catch {
                throw MoveFailure(underlying: error, moved: moved)
            }
            moved.append(move)
        }
        return moved
    }

    /// Puts `moved` back, newest first, and returns `original`. Stops at the first failure and
    /// locks out instead, so a store is never opened apart from its sidecars.
    private func restore(_ moved: [Move], after original: StoreLoadError) -> StoreLoadError {
        for move in moved.reversed() {
            do {
                try fileManager.moveItem(at: move.to, to: move.from)
            } catch {
                let nsError = error as NSError
                Logger.persistence.fault(
                    "Store move back failed: \(nsError.domain, privacy: .private) \(nsError.code, privacy: .private)"
                )
                return lockOut(StoreLoadError(step: .restore, underlying: nsError))
            }
        }
        return original
    }

    /// Leaves the marker that refuses every later call, and returns `error`.
    private func lockOut(_ error: StoreLoadError) -> StoreLoadError {
        let marker = storeURL.path + Self.lockoutSuffix
        if !fileManager.createFile(atPath: marker, contents: Data()) {
            Logger.persistence.fault("Store lockout marker couldn't be written")
        }
        lockedOutThisLaunch = true
        return error
    }

    private func lockoutRefusal() -> StoreLoadError? {
        guard isLockedOut else { return nil }
        return report(.lockedOut, NSError(domain: NSCocoaErrorDomain, code: NSFileWriteNoPermissionError))
    }

    // MARK: - Opening

    private func attempt(_ step: StoreLoadError.Step) -> Result<PersistenceController, StoreLoadError> {
        if let refusal = lockoutRefusal() { return .failure(refusal) }
        let controller = PersistenceController(storeURL: storeURL, loader: loader)
        if let error = controller.loadError {
            failedController = controller
            return .failure(report(step, error))
        }
        failedController = nil
        return .success(controller)
    }

    @discardableResult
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
