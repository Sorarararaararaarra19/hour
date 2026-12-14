import SwiftUI

@main
struct HourApp: App {
    @StateObject private var store = EventStore()
    @AppStorage("hour.theme", store: HourPreferences.defaults) private var themeIndex = 0
    @AppStorage("hour.dark", store: HourPreferences.defaults) private var dark = false
    @AppStorage("hour.font", store: HourPreferences.defaults) private var font = "標準"

    init() {
        #if DEBUG
        if ProcessInfo.processInfo.environment["HOUR_UI_TESTING"] == "1",
           ProcessInfo.processInfo.environment["HOUR_RESET_SAMPLE"] == "1" {
            HourPreferences.defaults.removePersistentDomain(forName: "hour.ui-test-preferences")
        }
        #endif
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .environment(\.hourPalette, HourPalette(index: themeIndex))
                .tint(HourPalette(index: themeIndex).green)
                .preferredColorScheme(dark ? .dark : .light)
                .fontDesign(font == "丸ゴシック" ? .rounded : font == "明朝" ? .serif : font == "等幅" ? .monospaced : .default)
                .environment(\.locale, Locale(identifier: "ja_JP"))
                .environment(\.calendar, MonthCalendar.gregorian())
        }
    }
}
