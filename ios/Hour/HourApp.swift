import SwiftUI

@main
struct HourApp: App {
    @StateObject private var store = EventStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .tint(HourTheme.green)
                .preferredColorScheme(.light)
                .environment(\.locale, Locale(identifier: "ja_JP"))
                .environment(\.calendar, MonthCalendar.gregorian())
        }
    }
}
