import Foundation
import SwiftData

enum Persistence {
    static let cloudKitContainerID = "iCloud.com.axelvandenheuvel.breeze"

    /// Launch argument that switches to an in-memory, non-syncing store for UI tests.
    static let uiTestingArgument = "-ui-testing"

    /// True for UI test launches and when the app hosts unit tests, which
    /// must never touch the real store.
    static var isTesting: Bool {
        let process = ProcessInfo.processInfo
        return process.arguments.contains(uiTestingArgument) || process.environment["XCTestConfigurationFilePath"] != nil
    }

    /// Whether this build carries the iCloud entitlement, from the
    /// `BREEZE_ICLOUD_SYNC` build setting. Unsigned builds (CI, local
    /// verification) turn it off: CloudKit terminates a process that lacks the
    /// entitlement, so they must not touch it.
    static var iCloudSyncEnabled: Bool {
        Bundle.main.object(forInfoDictionaryKey: "BreezeICloudSync") as? String == "YES"
    }

    /// The app's model container: synced to the iCloud private database, local
    /// only when the build has no iCloud entitlement, or in memory for UI tests.
    ///
    /// When the device has no iCloud account, CloudKit-backed SwiftData keeps
    /// working on-device and syncs once an account is available.
    static func makeContainer(
        inMemory: Bool = isTesting,
        sync: Bool = iCloudSyncEnabled
    ) -> ModelContainer {
        let schema = Schema(versionedSchema: BreezeSchemaV1.self)
        let configuration =
            if inMemory {
                ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
            } else {
                ModelConfiguration(schema: schema, cloudKitDatabase: sync ? .private(cloudKitContainerID) : .none)
            }
        do {
            return try ModelContainer(for: schema, migrationPlan: BreezeMigrationPlan.self, configurations: configuration)
        } catch {
            fatalError("Could not create the model container: \(error)")
        }
    }
}
