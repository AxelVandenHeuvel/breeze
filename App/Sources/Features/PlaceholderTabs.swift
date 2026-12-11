import SwiftUI

// Placeholder screens for the tab shell. Each is replaced by its real
// feature in the build order from docs/spec.md.

struct SettingsView: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView(
                "Settings",
                systemImage: "gearshape",
                description: Text("Units, hand and your exercise library appear here.")
            )
            .navigationTitle("Settings")
        }
    }
}
