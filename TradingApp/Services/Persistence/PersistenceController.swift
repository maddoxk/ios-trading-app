import CoreData
import Foundation
import os

extension Logger {
    /// Store loading, recovery and save failures. Logs error domains, codes and steps only:
    /// never file paths, store contents or account values.
    static let persistence = Logger(subsystem: Bundle.main.bundleIdentifier ?? "TradingApp", category: "persistence")
}

/// Wraps the Core Data stack (`Model.xcdatamodeld`, current version `ModelV2`).
/// Reads occur on `viewContext`; mutations run on background contexts and merge automatically.
/// Stores from an older model version are migrated in place with an inferred (lightweight) mapping.
///
/// A store that can't be opened is reported in `loadError`, never asserted on: the container then
/// has no persistent stores, so callers must check it before building anything on top (see
/// `StoreRecovery`).
final class PersistenceController {

    /// Adds the container's stores and returns the first error, or nil when every store opened.
    /// Injectable so tests and the `-simulateStoreLoadFailure` launch argument can force a failure.
    typealias StoreLoader = (NSPersistentContainer) -> Error?

    /// `loadPersistentStores`. SQLite stores load synchronously (`shouldAddStoreAsynchronously` is
    /// false), so the result is known before this returns.
    static let defaultLoader: StoreLoader = { container in
        var loadError: Error?
        container.loadPersistentStores { _, error in
            if let error, loadError == nil { loadError = error }
        }
        return loadError
    }

    /// Where the practice account is saved when no other URL is given.
    static var defaultStoreURL: URL {
        NSPersistentContainer.defaultDirectoryURL().appendingPathComponent("Model.sqlite")
    }

    let container: NSPersistentContainer
    /// Why the store didn't open, or nil when it did.
    let loadError: Error?

    var viewContext: NSManagedObjectContext {
        container.viewContext
    }

    /// `storeURL` opens a SQLite file at that location instead of the default one; tests use it
    /// to open a store written with an older model. Ignored when `inMemory` is set.
    init(inMemory: Bool = false, storeURL: URL? = nil, loader: StoreLoader = PersistenceController.defaultLoader) {
        let modelURL = Bundle(for: PersistenceController.self).url(forResource: "Model", withExtension: "momd")
        let managedObjectModel = modelURL.flatMap { NSManagedObjectModel(contentsOf: $0) }

        if let managedObjectModel {
            container = NSPersistentContainer(name: "Model", managedObjectModel: managedObjectModel)
        } else {
            container = NSPersistentContainer(name: "Model")
        }

        if let url = inMemory ? URL(fileURLWithPath: "/dev/null") : storeURL {
            let description = NSPersistentStoreDescription(url: url)
            description.type = NSSQLiteStoreType
            container.persistentStoreDescriptions = [description]
        }
        container.persistentStoreDescriptions.forEach { description in
            description.shouldMigrateStoreAutomatically = true
            description.shouldInferMappingModelAutomatically = true
        }

        loadError = loader(container)

        // A retry may open the store off the main thread; the view context belongs to main, so
        // configure it on its own queue (inline when this already runs on main).
        let viewContext = container.viewContext
        viewContext.performAndWait {
            viewContext.automaticallyMergesChangesFromParent = true
            viewContext.mergePolicy = NSMergeByPropertyObjectTrumpMergePolicy
        }
    }

    /// Detaches every store that was added, so its files can be moved safely.
    func removeStores() throws {
        let coordinator = container.persistentStoreCoordinator
        for store in coordinator.persistentStores {
            try coordinator.remove(store)
        }
    }

    func newBackgroundContext() -> NSManagedObjectContext {
        let context = container.newBackgroundContext()
        context.mergePolicy = NSMergeByPropertyObjectTrumpMergePolicy
        return context
    }
}
