import CoreData
import Foundation

/// Wraps the Core Data stack (`Model.xcdatamodeld`, current version `ModelV2`).
/// Reads occur on `viewContext`; mutations run on background contexts and merge automatically.
/// Stores from an older model version are migrated in place with an inferred (lightweight) mapping.
final class PersistenceController {

    let container: NSPersistentContainer

    var viewContext: NSManagedObjectContext {
        container.viewContext
    }

    /// `storeURL` opens a SQLite file at that location instead of the default one; tests use it
    /// to open a store written with an older model. Ignored when `inMemory` is set.
    init(inMemory: Bool = false, storeURL: URL? = nil) {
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

        container.loadPersistentStores { _, error in
            if let error {
                assertionFailure("Core Data store failed to load: \(error)")
            }
        }

        container.viewContext.automaticallyMergesChangesFromParent = true
        container.viewContext.mergePolicy = NSMergeByPropertyObjectTrumpMergePolicy
    }

    func newBackgroundContext() -> NSManagedObjectContext {
        let context = container.newBackgroundContext()
        context.mergePolicy = NSMergeByPropertyObjectTrumpMergePolicy
        return context
    }
}
