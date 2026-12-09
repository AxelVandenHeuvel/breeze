import SwiftData
import SwiftUI

@main
struct BreezeApp: App {
    private let container = Persistence.makeContainer()

    var body: some Scene {
        WindowGroup {
            RootView()
                .providingExerciseLibrary()
        }
        .modelContainer(container)
    }
}
