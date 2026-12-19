import SwiftUI

struct ContentView: View {
    @Environment(\.hourPalette) private var theme
    var body: some View {
        TabView {
            CalendarView()
                .tabItem { Label("Calendar", systemImage: "calendar") }
            MemoryListView()
                .tabItem { Label("memory", systemImage: "photo.on.rectangle.angled") }
            SettingsView()
                .tabItem { Label("設定", systemImage: "gearshape") }
        }
        .toolbarBackground(theme.white, for: .tabBar)
        .toolbarBackground(.visible, for: .tabBar)
    }
}

struct GroupHeader: View {
    @Environment(\.hourPalette) private var theme
    @Environment(\.hourTypography) private var typography
    @AppStorage("hour.groupName", store: HourPreferences.defaults) private var groupName = "わたしたち"
    @AppStorage("hour.memberName", store: HourPreferences.defaults) private var memberName = "自分"
    var body: some View {
        HStack(spacing: 8) {
            Spacer()
            Text(groupName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "わたしたち" : groupName)
                .font(typography.font(.subheadline).weight(.semibold)).lineLimit(2)
            Text(String(memberName.prefix(1))).font(typography.font(.caption).weight(.semibold))
                .frame(width: 30, height: 30)
                .background(theme.wash, in: Circle())
        }
        .foregroundStyle(theme.ink)
        .padding(.horizontal, 16).frame(minHeight: 52)
        .overlay(alignment: .bottom) { Rectangle().fill(theme.line).frame(height: 1) }
    }
}
