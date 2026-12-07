import Foundation
import SwiftData

enum Persistence {
    static let cloudKitContainerID = "iCloud.com.axelvandenheuvel.breeze"

    /// Launch argument that switches to an in-memory, non-syncing store for UI tests.
    static let uiTestingArgument = "-ui-testing"

    /// The app's model container: synced to the iCloud private database, or
    /// in memory when running UI tests.
    ///
    /// When the device has no iCloud account, CloudKit-backed SwiftData keeps
    /// working on-device and syncs once an account is available.
    static func makeContainer(inMemory: Bool = ProcessInfo.processInfo.arguments.contains(uiTestingArgument)) -> ModelContainer {
        let schema = Schema(versionedSchema: BreezeSchemaV1.self)
        let configuration =
            inMemory
            ? ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
            : ModelConfiguration(schema: schema, cloudKitDatabase: .private(cloudKitContainerID))
        do {
            return try ModelContainer(for: schema, migrationPlan: BreezeMigrationPlan.self, configurations: configuration)
        } catch {
            fatalError("Could not create the model container: \(error)")
        }
    }
}
