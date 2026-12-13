import SwiftUI

struct ContentView: View {
    var body: some View {
        TabView {
            CalendarView()
                .tabItem { Label("Calendar", systemImage: "calendar") }
            MemoryListView()
                .tabItem { Label("memory", systemImage: "photo.on.rectangle.angled") }
            SettingsView()
                .tabItem { Label("設定", systemImage: "gearshape") }
        }
        .toolbarBackground(HourTheme.white, for: .tabBar)
        .toolbarBackground(.visible, for: .tabBar)
    }
}

struct GroupHeader: View {
    var body: some View {
        HStack(spacing: 8) {
            Spacer()
            Text("わたしたち").font(.subheadline.weight(.semibold))
            Text("自").font(.caption.weight(.semibold))
                .frame(width: 30, height: 30)
                .background(HourTheme.wash, in: Circle())
        }
        .foregroundStyle(HourTheme.ink)
        .padding(.horizontal, 16).frame(minHeight: 52)
        .overlay(alignment: .bottom) { Rectangle().fill(HourTheme.line).frame(height: 1) }
    }
}
