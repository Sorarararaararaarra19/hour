import SwiftUI

struct ContentView: View {
    @Environment(\.hourPalette) private var theme
    @State private var tab = Tab.calendar
    @State private var widgetRequest: WidgetRequest?

    private enum Tab: String, CaseIterable {
        case wish = "Wish", calendar = "Calendar", memory = "memory"
        var icon: String {
            switch self { case .wish: "star"; case .calendar: "calendar"; case .memory: "photo" }
        }
    }

    var body: some View {
        // A real layout row, rather than a safe-area inset on UITabBarController,
        // keeps every child page and its Add button above the custom tab bar.
        VStack(spacing: 0) {
            TabView(selection: $tab) {
                WishListView()
                    .tabItem { Label("Wish", systemImage: "star") }.tag(Tab.wish)
                    .toolbar(.hidden, for: .tabBar)
                CalendarView(widgetRequest: widgetRequest)
                    .tabItem { Label("Calendar", systemImage: "calendar") }.tag(Tab.calendar)
                    .toolbar(.hidden, for: .tabBar)
                MemoryListView(widgetRequest: widgetRequest)
                    .tabItem { Label("memory", systemImage: "photo") }.tag(Tab.memory)
                    .toolbar(.hidden, for: .tabBar)
            }
            .toolbar(.hidden, for: .tabBar)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
            HStack(spacing: 12) {
                ForEach(Tab.allCases, id: \.self) { item in
                    Button { tab = item } label: {
                        VStack(spacing: 4) {
                            Image(systemName: item.icon).font(.system(size: 22, weight: .medium))
                            Text(item.rawValue).font(.system(.caption).weight(.medium))
                                .lineLimit(1).minimumScaleFactor(0.8)
                        }
                        .frame(maxWidth: .infinity, minHeight: 54)
                        .foregroundStyle(tab == item ? theme.ink : theme.muted)
                        .background(theme.white)
                        .overlay(alignment: .top) {
                            Rectangle().fill(tab == item ? theme.green : .clear).frame(width: 28, height: 2)
                                .allowsHitTesting(false)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(item.rawValue)
                    .accessibilityIdentifier("tab-" + item.rawValue)
                    .accessibilityAddTraits(tab == item ? [.isSelected] : [])
                }
            }
            .padding(.horizontal, 20).padding(.vertical, 8)
            .background(theme.white)
            .overlay(alignment: .top) { Rectangle().fill(theme.line).frame(height: 0.5).allowsHitTesting(false) }
            .accessibilityElement(children: .contain).accessibilityIdentifier("hourTabBar")
        }
        .background(theme.paper)
        .onOpenURL { url in
            guard let route = WidgetRoute(url: url) else { return }
            if case .memory = route { tab = .memory }
            else { tab = .calendar }
            widgetRequest = WidgetRequest(route: route)
        }
    }
}

struct GroupHeader: View {
    @Environment(\.hourPalette) private var theme
    @State private var showingSettings = false
    var body: some View {
        HStack {
            Spacer(minLength: 0)
            Button { showingSettings = true } label: {
                Image(systemName: "gearshape").font(.system(size: 22, weight: .regular))
                    .frame(minWidth: 44, minHeight: 44)
            }.accessibilityLabel("設定").accessibilityIdentifier("openSettings")
        }
        .foregroundStyle(theme.ink)
        .accessibilityElement(children: .contain).accessibilityIdentifier("hourHeader")
        .sheet(isPresented: $showingSettings) { SettingsView(presented: true) }
    }
}
