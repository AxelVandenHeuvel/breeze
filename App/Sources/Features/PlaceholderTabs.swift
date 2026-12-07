import SwiftUI

// Placeholder screens for the tab shell. Each is replaced by its real
// feature in the build order from docs/spec.md.

struct TodayView: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView(
                "No workout yet",
                systemImage: "figure.strengthtraining.traditional",
                description: Text("Logging arrives in the next build step.")
            )
            .navigationTitle("Today")
        }
    }
}

struct CalendarView: View {
    let openToday: () -> Void

    var body: some View {
        NavigationStack {
            ContentUnavailableView(
                "Calendar",
                systemImage: "calendar",
                description: Text("Your training month appears here.")
            )
            .navigationTitle("Calendar")
        }
    }
}

struct TemplatesView: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView(
                "No templates",
                systemImage: "list.bullet.rectangle",
                description: Text("Templates for your split appear here.")
            )
            .navigationTitle("Templates")
        }
    }
}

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
