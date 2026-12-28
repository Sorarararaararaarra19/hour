import SwiftUI

struct ContentView: View {
    @Environment(\.hourPalette) private var theme
    @State private var tab = Tab.calendar
    @State private var widgetRequest: WidgetRequest?

    private enum Tab { case wish, calendar, memory }

    var body: some View {
        TabView(selection: $tab) {
            WishListView()
                .tabItem { Label("Wish", systemImage: "heart") }
                .tag(Tab.wish)
            CalendarView(widgetRequest: widgetRequest)
                .tabItem { Label("Calendar", systemImage: "calendar") }
                .tag(Tab.calendar)
            MemoryListView(widgetRequest: widgetRequest)
                .tabItem { Label("memory", systemImage: "photo.on.rectangle.angled") }
                .tag(Tab.memory)
        }
        .onOpenURL { url in
            guard let route = WidgetRoute(url: url) else { return }
            if case .memory = route { tab = .memory }
            else { tab = .calendar }
            widgetRequest = WidgetRequest(route: route)
        }
        .toolbarBackground(theme.white, for: .tabBar)
        .toolbarBackground(.visible, for: .tabBar)
    }
}

struct GroupHeader: View {
    @Environment(\.hourPalette) private var theme
    @Environment(\.hourTypography) private var typography
    @AppStorage("hour.groupName", store: HourPreferences.defaults) private var groupName = "わたしたち"
    @State private var showingSettings = false
    var body: some View {
        HStack(spacing: 8) {
            Text("hour").font(typography.font(.title2).bold())
            Spacer()
            Text(groupName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "わたしたち" : groupName)
                .font(typography.font(.subheadline).weight(.semibold)).lineLimit(2)
            Button { showingSettings = true } label: {
                Image(systemName: "gearshape").frame(minWidth: 44, minHeight: 44)
            }.accessibilityLabel("設定").accessibilityIdentifier("openSettings")
        }
        .foregroundStyle(theme.ink)
        .padding(.horizontal, 16).frame(minHeight: 52)
        .overlay(alignment: .bottom) { Rectangle().fill(theme.line).frame(height: 1) }
        .sheet(isPresented: $showingSettings) { SettingsView(presented: true) }
    }
}
