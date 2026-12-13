import SwiftUI

struct ContentView: View {
    var body: some View {
        TabView {
            CalendarView()
                .tabItem { Label("Calendar", systemImage: "calendar") }
            EntryView(title: "memory", symbol: "photo.on.rectangle.angled",
                      message: "大切な日の記録を、ここに。", detail: "写真やひとことの記録は、今後追加する予定です。")
                .tabItem { Label("memory", systemImage: "photo.on.rectangle.angled") }
            EntryView(title: "設定", symbol: "gearshape", message: "hour", detail: "iOS 試作版 · 予定はこの端末に保存されます。")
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

private struct EntryView: View {
    let title: String
    let symbol: String
    let message: String
    let detail: String

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text(title).font(.title2.bold())
                VStack(alignment: .leading, spacing: 16) {
                    Image(systemName: symbol).font(.largeTitle).foregroundStyle(HourTheme.green)
                    Text(message).font(.headline)
                    Text(detail).font(.subheadline).foregroundStyle(HourTheme.muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(20)
                .background(HourTheme.white, in: RoundedRectangle(cornerRadius: 12))
                .overlay { RoundedRectangle(cornerRadius: 12).stroke(HourTheme.line) }
            }.padding(16)
        }
        .foregroundStyle(HourTheme.ink)
        .background(HourTheme.paper)
    }
}
