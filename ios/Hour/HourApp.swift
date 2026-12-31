import SwiftUI
import UIKit

@main
struct HourApp: App {
    @StateObject private var store = EventStore()
    @AppStorage("hour.theme", store: HourPreferences.defaults) private var themeIndex = 0
    @AppStorage("hour.dark", store: HourPreferences.defaults) private var dark = false
    @AppStorage("hour.themeHex", store: HourPreferences.defaults) private var themeHex = -1
    @AppStorage("hour.appearance", store: HourPreferences.defaults) private var appearance = ""
    @AppStorage("hour.font", store: HourPreferences.defaults) private var font = "標準"
    @AppStorage("hour.milestones", store: HourPreferences.defaults) private var milestones = ""
    @AppStorage("hour.firstWeekday", store: HourPreferences.defaults) private var firstWeekday = 2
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
                .environment(\.hourPalette, palette)
                .tint(palette.green)
                .hourAppearance()
                .hourTextSize()
                .environment(\.hourTypography, typography)
                .font(typography.font(.body))
                .environment(\.locale, Locale(identifier: "ja_JP"))
                .environment(\.calendar, MonthCalendar.gregorian(firstWeekday: firstWeekday))
                .onChange(of: store.library, initial: true) { _, _ in updateWidgets() }
                .onChange(of: themeIndex) { _, _ in updateWidgets() }
                .onChange(of: themeHex) { _, _ in updateWidgets() }
                .onChange(of: appearance) { _, _ in updateWidgets() }
                .onChange(of: dark) { _, _ in updateWidgets() }
                .onChange(of: milestones) { _, _ in updateWidgets() }
                .onChange(of: scenePhase) { _, phase in if phase == .active { updateWidgets() } }
        }
    }

    private func updateWidgets() {
        let selectedDark: Bool
        switch appearance {
        case "dark": selectedDark = true
        case "light": selectedDark = false
        case "system": selectedDark = UITraitCollection.current.userInterfaceStyle == .dark
        default: selectedDark = dark
        }
        store.updateWidgetSnapshot(themeIndex: themeIndex, dark: selectedDark, milestones: Milestone.decode(milestones), accentHex: palette.customHex)
    }
    private var palette: HourPalette {
        HourPalette(index: themeIndex, customHex: (0...0xffffff).contains(themeHex) ? UInt32(themeHex) : nil)
    }
}
