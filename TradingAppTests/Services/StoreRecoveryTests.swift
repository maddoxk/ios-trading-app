import CoreData
import XCTest
import RxBlocking
@testable import TradingApp

/// Opening the saved practice account, and recovering when it can't be opened, without ever
/// deleting or overwriting the user's files.
final class StoreRecoveryTests: XCTestCase {

    private var directory: URL!
    private var storeURL: URL!
    /// Dec 23, 2026, 10:15:00 UTC.
    private let fixedNow = Date(timeIntervalSince1970: 1_798_020_900)
    private let suffix = ".unopened-20261223T101500Z"

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("StoreRecoveryTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        storeURL = directory.appendingPathComponent("Model.sqlite")
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    // MARK: - Helpers

    private func fileNames() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: directory.path).sorted()
    }

    private func write(_ text: String, to name: String) throws {
        try Data(text.utf8).write(to: directory.appendingPathComponent(name))
    }

    private func contents(of name: String) throws -> String {
        String(decoding: try Data(contentsOf: directory.appendingPathComponent(name)), as: UTF8.self)
    }

    private func writeCorruptStore() throws {
        try write("These bytes are not a SQLite database.", to: "Model.sqlite")
    }

    /// Writes a real store with a $500 practice account, then closes it.
    private func writeValidStore() throws {
        let persistence = PersistenceController(storeURL: storeURL)
        XCTAssertNil(persistence.loadError)
        let repository = PortfolioRepository(persistenceController: persistence)
        _ = try repository.resetAccount(startingCash: 500).toBlocking().single()
        try persistence.removeStores()
    }

    private static let simulatedError = NSError(domain: NSCocoaErrorDomain, code: NSPersistentStoreOpenError)

    /// Fails the first `failures` opens without touching disk, then opens normally.
    private func failingLoader(failures: Int) -> PersistenceController.StoreLoader {
        var remaining = failures
        return { container in
            guard remaining > 0 else { return PersistenceController.defaultLoader(container) }
            remaining -= 1
            return Self.simulatedError
        }
    }

    private func recovery(
        loader: @escaping PersistenceController.StoreLoader = PersistenceController.defaultLoader,
        fileManager: FileManager = .default
    ) -> StoreRecovery {
        StoreRecovery(storeURL: storeURL, loader: loader, fileManager: fileManager, now: { [fixedNow] in fixedNow })
    }

    private func assertOpened(
        _ result: Result<PersistenceController, StoreLoadError>,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws -> PersistenceController {
        let persistence = try result.get()
        XCTAssertNil(persistence.loadError, file: file, line: line)
        let stores = persistence.container.persistentStoreCoordinator.persistentStores
        XCTAssertEqual(stores.map { $0.url?.standardizedFileURL }, [storeURL.standardizedFileURL], file: file, line: line)
        return persistence
    }

    private func failure(_ result: Result<PersistenceController, StoreLoadError>) throws -> StoreLoadError {
        guard case .failure(let error) = result else {
            XCTFail("Expected a failure")
            throw Self.simulatedError
        }
        return error
    }

    // MARK: - Loading

    func testPersistenceControllerReportsALoadFailureInsteadOfAsserting() throws {
        try writeCorruptStore()
        let persistence = PersistenceController(storeURL: storeURL)
        XCTAssertNotNil(persistence.loadError)
        XCTAssertTrue(persistence.container.persistentStoreCoordinator.persistentStores.isEmpty)

        XCTAssertNil(PersistenceController(inMemory: true).loadError, "The in-memory store still opens")
    }

    func testACorruptStoreLaunchesTheRecoveryStateNotTheApp() throws {
        try writeCorruptStore()
        let recovery = recovery()

        guard case .storeUnavailable(let unavailable) = AppDependencies.launch(recovery: recovery) else {
            return XCTFail("A corrupt store must not build the app")
        }
        XCTAssertTrue(unavailable === recovery)
        XCTAssertEqual(try contents(of: "Model.sqlite"), "These bytes are not a SQLite database.", "Left exactly as it was")
    }

    func testAnInjectedLoaderFailureIsReportedWithoutTouchingDisk() throws {
        let error = try failure(recovery(loader: failingLoader(failures: 1)).open())
        XCTAssertEqual(error.step, .load)
        XCTAssertEqual(error.underlying.domain, NSCocoaErrorDomain)
        XCTAssertEqual(error.underlying.code, NSPersistentStoreOpenError)
        XCTAssertEqual(try fileNames(), [], "Nothing was created")
    }

    func testRetryOpensAValidStoreOnAFreshContainerAndItsDataIsReadable() throws {
        try writeCorruptStore()
        let recovery = recovery()
        XCTAssertEqual(try failure(recovery.open()).step, .load)

        // The file is fixed (here: replaced with a valid store holding a $500 account).
        try FileManager.default.removeItem(at: storeURL)
        try writeValidStore()

        let persistence = try assertOpened(recovery.retry())
        let repository = PortfolioRepository(persistenceController: persistence)
        XCTAssertEqual(try repository.account.toBlocking().first()?.startingCash, 500)
    }

    func testARetryThatStillFailsIsReportedAsARetry() throws {
        try writeCorruptStore()
        let recovery = recovery()
        _ = recovery.open()
        XCTAssertEqual(try failure(recovery.retry()).step, .retry)
    }

    // MARK: - Starting a new account

    func testStartNewAccountRenamesTheStoreAndSidecarsKeepingTheirBytesThenOpensAnEmptyStore() throws {
        try write("old store", to: "Model.sqlite")
        try write("old wal", to: "Model.sqlite-wal")
        try write("old shm", to: "Model.sqlite-shm")
        let recovery = recovery(loader: failingLoader(failures: 1))
        _ = recovery.open()

        let persistence = try assertOpened(recovery.startNewAccount())

        let names = try fileNames()
        XCTAssertTrue(names.contains("Model.sqlite"), "A new store at the original URL")
        XCTAssertEqual(names.filter { $0.contains(".unopened-") }, [
            "Model.sqlite-shm" + suffix, "Model.sqlite-wal" + suffix, "Model.sqlite" + suffix
        ])
        XCTAssertEqual(try contents(of: "Model.sqlite" + suffix), "old store")
        XCTAssertEqual(try contents(of: "Model.sqlite-wal" + suffix), "old wal")
        XCTAssertEqual(try contents(of: "Model.sqlite-shm" + suffix), "old shm")

        // Fresh and empty: the first repository creates the default practice account.
        let context = persistence.newBackgroundContext()
        context.performAndWait {
            XCTAssertEqual(try? context.count(for: NSFetchRequest<NSManagedObject>(entityName: "Account")), 0)
        }
        let repository = PortfolioRepository(persistenceController: persistence)
        XCTAssertEqual(try repository.account.toBlocking().first()?.startingCash, 10_000)
    }

    func testStartNewAccountMovesOnlyTheStoreWhenTheSidecarsAreAbsent() throws {
        try writeCorruptStore()
        let recovery = recovery()
        _ = recovery.open()

        _ = try assertOpened(recovery.startNewAccount())
        XCTAssertEqual(try fileNames().filter { $0.contains(".unopened-") }, ["Model.sqlite" + suffix])
        XCTAssertEqual(try contents(of: "Model.sqlite" + suffix), "These bytes are not a SQLite database.")
    }

    func testStartNewAccountDetachesAPartlyAddedStoreBeforeMovingItsFiles() throws {
        try writeValidStore()
        // The first open adds the store but still reports an error; later opens work.
        var containers: [NSPersistentContainer] = []
        let recovery = recovery(loader: { container in
            containers.append(container)
            let error = PersistenceController.defaultLoader(container)
            return containers.count == 1 ? Self.simulatedError : error
        })
        _ = try failure(recovery.open())
        let partlyOpened = try XCTUnwrap(containers.first).persistentStoreCoordinator
        XCTAssertEqual(partlyOpened.persistentStores.count, 1, "Partly added")

        _ = try assertOpened(recovery.startNewAccount())
        XCTAssertTrue(partlyOpened.persistentStores.isEmpty, "Detached before its files moved")
        XCTAssertTrue(try fileNames().contains("Model.sqlite" + suffix))
        XCTAssertEqual(containers.count, 2, "A fresh container for the new store")
    }

    func testANewStoreThatFailsToOpenPutsTheOriginalsBackAndRetryOpensTheOldAccount() throws {
        try writeValidStore()
        let originals = try fileNames()
        let originalBytes = try originals.map { try Data(contentsOf: directory.appendingPathComponent($0)) }
        XCTAssertTrue(originals.contains("Model.sqlite"))

        // Open 1 fails without touching disk. Open 2 (the new store) really creates files, then
        // reports an error, as a full disk might. Open 3 (Try again) opens normally.
        var opens = 0
        let recovery = recovery(loader: { container in
            opens += 1
            switch opens {
            case 1: return Self.simulatedError
            case 2:
                _ = PersistenceController.defaultLoader(container)
                return Self.simulatedError
            default: return PersistenceController.defaultLoader(container)
            }
        })
        _ = recovery.open()

        XCTAssertEqual(try failure(recovery.startNewAccount()).step, .startNew)
        let names = try fileNames()
        XCTAssertEqual(names.filter { !$0.contains(".failed-new-") }, originals, "The originals are back under their names")
        XCTAssertTrue(names.contains("Model.sqlite.failed-new-20261223T101500Z"), "The new store's file is kept aside")
        XCTAssertFalse(names.contains { $0.contains(".unopened-") })
        for (name, bytes) in zip(originals, originalBytes) {
            XCTAssertEqual(try Data(contentsOf: directory.appendingPathComponent(name)), bytes, "\(name) byte for byte")
        }
        XCTAssertFalse(recovery.isLockedOut)

        let persistence = try assertOpened(recovery.retry())
        let repository = PortfolioRepository(persistenceController: persistence)
        XCTAssertEqual(try repository.account.toBlocking().first()?.startingCash, 500, "Try again opens the old account")
    }

    func testFailingToMoveTheNewStoreAsideLocksOutWithTheOriginalsStillAside() throws {
        try write("old store", to: "Model.sqlite")
        // Open 2 creates the new store and fails; moving its file aside (move 2) then fails.
        var opens = 0
        let recovery = recovery(loader: { container in
            opens += 1
            if opens == 2 { _ = PersistenceController.defaultLoader(container) }
            return Self.simulatedError
        }, fileManager: FailingMoveFileManager(failOnMoves: [2]))
        _ = recovery.open()

        XCTAssertEqual(try failure(recovery.startNewAccount()).step, .restore)
        XCTAssertTrue(recovery.isLockedOut)
        XCTAssertEqual(try contents(of: "Model.sqlite" + suffix), "old store", "Never put back over the new file")
        XCTAssertEqual(try failure(recovery.retry()).step, .lockedOut)
        XCTAssertEqual(opens, 2, "Nothing opens the original location again")
    }

    func testAFailedMoveCreatesNoStoreAndPutsBackWhatAlreadyMoved() throws {
        try write("old store", to: "Model.sqlite")
        try write("old wal", to: "Model.sqlite-wal")
        let before = try fileNames()
        let fileManager = FailingMoveFileManager(failOnMoves: [2])
        let recovery = recovery(loader: failingLoader(failures: 1), fileManager: fileManager)
        _ = recovery.open()

        let error = try failure(recovery.startNewAccount())
        XCTAssertEqual(error.step, .move)
        XCTAssertEqual(try fileNames(), before, "No new store, and the store moved back beside its WAL")
        XCTAssertEqual(try contents(of: "Model.sqlite"), "old store")
        XCTAssertEqual(try contents(of: "Model.sqlite-wal"), "old wal")
        XCTAssertEqual(fileManager.moves.count, 3, "Store moved, WAL failed, store moved back")
        XCTAssertFalse(recovery.isLockedOut)
    }

    func testAFailureOnTheShmPutsTheWalThenTheStoreBackWithTheirBytes() throws {
        try write("old store", to: "Model.sqlite")
        try write("old wal", to: "Model.sqlite-wal")
        try write("old shm", to: "Model.sqlite-shm")
        let fileManager = FailingMoveFileManager(failOnMoves: [3])
        let recovery = recovery(loader: failingLoader(failures: 1), fileManager: fileManager)
        _ = recovery.open()

        XCTAssertEqual(try failure(recovery.startNewAccount()).step, .move)
        XCTAssertEqual(fileManager.moves.map(\.to), [
            "Model.sqlite" + suffix, "Model.sqlite-wal" + suffix, "Model.sqlite-shm" + suffix,
            "Model.sqlite-wal", "Model.sqlite"
        ], "Newest first: the WAL goes back before the store")
        XCTAssertEqual(try fileNames(), ["Model.sqlite", "Model.sqlite-shm", "Model.sqlite-wal"])
        XCTAssertEqual(try contents(of: "Model.sqlite"), "old store")
        XCTAssertEqual(try contents(of: "Model.sqlite-wal"), "old wal")
        XCTAssertEqual(try contents(of: "Model.sqlite-shm"), "old shm")
    }

    func testAFailedPutBackLocksOutEveryLaterCallInThisLaunchAndTheNext() throws {
        try write("old store", to: "Model.sqlite")
        try write("old wal", to: "Model.sqlite-wal")
        var opens = 0
        let loader: PersistenceController.StoreLoader = { container in
            opens += 1
            return opens == 1 ? Self.simulatedError : PersistenceController.defaultLoader(container)
        }
        // Move 2 (the WAL) fails, and so does move 3: putting the store back.
        let recovery = recovery(loader: loader, fileManager: FailingMoveFileManager(failOnMoves: [2, 3]))
        _ = recovery.open()

        XCTAssertEqual(try failure(recovery.startNewAccount()).step, .restore)
        XCTAssertTrue(recovery.isLockedOut)
        XCTAssertEqual(try failure(recovery.retry()).step, .lockedOut)
        XCTAssertEqual(try failure(recovery.startNewAccount()).step, .lockedOut)
        XCTAssertEqual(try failure(recovery.open()).step, .lockedOut)
        XCTAssertEqual(opens, 1, "No container was ever opened at the original location again")
        XCTAssertEqual(try fileNames(), ["Model.sqlite-wal", "Model.sqlite.restore-failed", "Model.sqlite" + suffix])
        XCTAssertEqual(try contents(of: "Model.sqlite" + suffix), "old store")
        XCTAssertEqual(try contents(of: "Model.sqlite-wal"), "old wal")

        // The next launch refuses too, so the WAL is never paired with a new store.
        let nextLaunch = StoreRecovery(storeURL: storeURL, loader: loader)
        XCTAssertTrue(nextLaunch.isLockedOut)
        XCTAssertEqual(try failure(nextLaunch.open()).step, .lockedOut)
        XCTAssertEqual(opens, 1)
    }

    func testALockoutHoldsForThisLaunchEvenIfItsMarkerCantBeWritten() throws {
        try write("old store", to: "Model.sqlite")
        try write("old wal", to: "Model.sqlite-wal")
        let fileManager = FailingMoveFileManager(failOnMoves: [2, 3])
        fileManager.refusesNewFiles = true
        let recovery = recovery(loader: failingLoader(failures: 1), fileManager: fileManager)
        _ = recovery.open()

        XCTAssertEqual(try failure(recovery.startNewAccount()).step, .restore)
        XCTAssertFalse(try fileNames().contains("Model.sqlite.restore-failed"))
        XCTAssertTrue(recovery.isLockedOut)
        XCTAssertEqual(try failure(recovery.retry()).step, .lockedOut)
    }

    func testATimestampCollisionFailsSafelyAndNeverOverwrites() throws {
        try write("old store", to: "Model.sqlite")
        try write("set aside earlier", to: "Model.sqlite" + suffix)
        let recovery = recovery(loader: failingLoader(failures: 1))
        _ = recovery.open()

        XCTAssertEqual(try failure(recovery.startNewAccount()).step, .move)
        XCTAssertEqual(try fileNames(), ["Model.sqlite", "Model.sqlite" + suffix])
        XCTAssertEqual(try contents(of: "Model.sqlite"), "old store")
        XCTAssertEqual(try contents(of: "Model.sqlite" + suffix), "set aside earlier")
    }

    func testStartNewAccountMovesNothingForAnInMemoryStore() throws {
        let fileManager = FailingMoveFileManager(failOnMoves: [])
        let recovery = StoreRecovery(
            storeURL: URL(fileURLWithPath: "/dev/null"),
            loader: failingLoader(failures: 1),
            fileManager: fileManager
        )
        _ = recovery.open()

        XCTAssertNil(try recovery.startNewAccount().get().loadError)
        XCTAssertTrue(fileManager.moves.isEmpty, "/dev/null is never moved")
    }

    func testAMoveThatFailsAtOnceLeavesTheFilesUntouched() throws {
        try write("old store", to: "Model.sqlite")
        let recovery = recovery(fileManager: FailingMoveFileManager(failOnMoves: [1]))
        _ = recovery.open()

        XCTAssertEqual(try failure(recovery.startNewAccount()).step, .move)
        XCTAssertEqual(try fileNames(), ["Model.sqlite"])
        XCTAssertEqual(try contents(of: "Model.sqlite"), "old store")
    }

    func testTimestampSuffixIsUTCAndLocaleIndependent() {
        XCTAssertEqual(StoreRecovery.timestampFormatter.string(from: fixedNow), "20261223T101500Z")
        XCTAssertEqual(StoreRecovery.sidecarSuffixes, ["", "-wal", "-shm"])
    }

    // MARK: - Launch arguments

    func testLaunchArgumentsPickTheStore() throws {
        XCTAssertEqual(AppDependencies.storeRecovery(arguments: []).storeURL, PersistenceController.defaultStoreURL)
        XCTAssertEqual(AppDependencies.storeRecovery(arguments: ["-inMemoryPersistence"]).storeURL.path, "/dev/null")

        // A throwaway store whose first open fails and whose retry opens.
        let simulated = AppDependencies.storeRecovery(arguments: ["-inMemoryPersistence", "-simulateStoreLoadFailure"])
        XCTAssertNotEqual(simulated.storeURL, PersistenceController.defaultStoreURL)
        XCTAssertTrue(simulated.storeURL.path.hasPrefix(FileManager.default.temporaryDirectory.path))
        defer { try? FileManager.default.removeItem(at: simulated.storeURL.deletingLastPathComponent()) }
        XCTAssertEqual(try failure(simulated.open()).step, .load)
        XCTAssertNil(try simulated.retry().get().loadError)

        // Each launch clears the throwaway folders of earlier ones, and only those.
        let unrelated = FileManager.default.temporaryDirectory.appendingPathComponent("Unrelated-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: unrelated, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: unrelated) }
        let next = AppDependencies.storeRecovery(arguments: ["-simulateStoreLoadFailure"])
        defer { try? FileManager.default.removeItem(at: next.storeURL.deletingLastPathComponent()) }
        XCTAssertFalse(FileManager.default.fileExists(atPath: simulated.storeURL.deletingLastPathComponent().path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: next.storeURL.deletingLastPathComponent().path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: unrelated.path))
    }
}

/// Fails the moves numbered in `failOnMoves` (1-based) and lets every other one through.
/// Records each attempted move by file name.
private final class FailingMoveFileManager: FileManager {
    private let failOnMoves: Set<Int>
    private(set) var moves: [(from: String, to: String)] = []
    /// Makes `createFile` fail, like a full disk.
    var refusesNewFiles = false

    init(failOnMoves: Set<Int>) {
        self.failOnMoves = failOnMoves
        super.init()
    }

    override func moveItem(at srcURL: URL, to dstURL: URL) throws {
        moves.append((srcURL.lastPathComponent, dstURL.lastPathComponent))
        if failOnMoves.contains(moves.count) {
            throw NSError(domain: NSCocoaErrorDomain, code: NSFileWriteNoPermissionError)
        }
        try super.moveItem(at: srcURL, to: dstURL)
    }

    override func createFile(atPath path: String, contents data: Data?, attributes attr: [FileAttributeKey: Any]? = nil) -> Bool {
        refusesNewFiles ? false : super.createFile(atPath: path, contents: data, attributes: attr)
    }
}
