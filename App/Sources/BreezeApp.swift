import SwiftData
import SwiftUI

@main
struct BreezeApp: App {
    private let container: ModelContainer

    init() {
        container = Persistence.makeContainer()
        #if DEBUG
            // Only ever into the in-memory store of a UI testing launch.
            if Persistence.isTesting && SampleData.isRequested {
                SampleData.insert(into: container.mainContext)
            }
        #endif
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .providingExerciseLibrary()
        }
        .modelContainer(container)
    }
}
