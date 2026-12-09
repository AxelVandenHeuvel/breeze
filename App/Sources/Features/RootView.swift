import SwiftUI

enum AppTab: Hashable {
    case today, calendar, templates, settings
}

struct RootView: View {
    @State private var selection: AppTab = .today

    var body: some View {
        TabView(selection: $selection) {
            Tab("Today", systemImage: "figure.strengthtraining.traditional", value: .today) {
                TodayView()
            }
            Tab("Calendar", systemImage: "calendar", value: .calendar) {
                CalendarView(openToday: { selection = .today })
            }
            Tab("Templates", systemImage: "list.bullet.rectangle", value: .templates) {
                TemplatesView()
            }
            Tab("Settings", systemImage: "gearshape", value: .settings) {
                SettingsView()
            }
        }
    }
}

#Preview {
    RootView()
        .providingExerciseLibrary()
        .modelContainer(Persistence.makeContainer(inMemory: true))
}
