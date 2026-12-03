import CoreData
import Foundation

/// Wraps the Core Data stack (`Model.xcdatamodeld`).
/// Reads occur on `viewContext`; mutations run on background contexts and merge automatically.
final class PersistenceController {

    let container: NSPersistentContainer

    var viewContext: NSManagedObjectContext {
        container.viewContext
    }

    init(inMemory: Bool = false) {
        let modelURL = Bundle(for: PersistenceController.self).url(forResource: "Model", withExtension: "momd")
        let managedObjectModel = modelURL.flatMap { NSManagedObjectModel(contentsOf: $0) }

        if let managedObjectModel {
            container = NSPersistentContainer(name: "Model", managedObjectModel: managedObjectModel)
        } else {
            container = NSPersistentContainer(name: "Model")
        }

        if inMemory {
            let description = NSPersistentStoreDescription()
            description.type = NSSQLiteStoreType
            description.url = URL(fileURLWithPath: "/dev/null")
            description.shouldMigrateStoreAutomatically = true
            description.shouldInferMappingModelAutomatically = true
            container.persistentStoreDescriptions = [description]
        } else {
            container.persistentStoreDescriptions.forEach { description in
                description.shouldMigrateStoreAutomatically = true
                description.shouldInferMappingModelAutomatically = true
            }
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
