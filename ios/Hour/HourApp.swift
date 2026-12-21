import SwiftUI

@main
struct HourApp: App {
    @StateObject private var store = EventStore()
    @AppStorage("hour.theme", store: HourPreferences.defaults) private var themeIndex = 0
    @AppStorage("hour.dark", store: HourPreferences.defaults) private var dark = false
    @AppStorage("hour.font", store: HourPreferences.defaults) private var font = "標準"
    @AppStorage("hour.milestones", store: HourPreferences.defaults) private var milestones = ""
    @Environment(\.scenePhase) private var scenePhase

    init() {
        #if DEBUG
        if ProcessInfo.processInfo.environment["HOUR_UI_TESTING"] == "1",
           ProcessInfo.processInfo.environment["HOUR_RESET_SAMPLE"] == "1" {
            HourPreferences.defaults.removePersistentDomain(forName: "hour.ui-test-preferences")
        }
        #endif
    }

    var body: some Scene {
        let typography = HourTypography(id: font)
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .environment(\.hourPalette, HourPalette(index: themeIndex))
                .tint(HourPalette(index: themeIndex).green)
                .preferredColorScheme(dark ? .dark : .light)
                .environment(\.hourTypography, typography)
                .font(typography.font(.body))
                .environment(\.locale, Locale(identifier: "ja_JP"))
                .environment(\.calendar, MonthCalendar.gregorian())
                .onChange(of: store.library, initial: true) { _, _ in updateWidgets() }
                .onChange(of: themeIndex) { _, _ in updateWidgets() }
                .onChange(of: dark) { _, _ in updateWidgets() }
                .onChange(of: milestones) { _, _ in updateWidgets() }
                .onChange(of: scenePhase) { _, phase in if phase == .active { updateWidgets() } }
        }
    }

    private func updateWidgets() {
        store.updateWidgetSnapshot(themeIndex: themeIndex, dark: dark, milestones: Milestone.decode(milestones))
    }
}
