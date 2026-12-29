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
        // Keep each navigation stack alive without an invisible system tab
        // bar negotiating a second safe area with the custom navigation.
        ZStack {
            WishListView()
                .opacity(tab == .wish ? 1 : 0)
                .allowsHitTesting(tab == .wish).accessibilityHidden(tab != .wish)
            CalendarView(widgetRequest: widgetRequest)
                .opacity(tab == .calendar ? 1 : 0)
                .allowsHitTesting(tab == .calendar).accessibilityHidden(tab != .calendar)
            MemoryListView(widgetRequest: widgetRequest)
                .opacity(tab == .memory ? 1 : 0)
                .allowsHitTesting(tab == .memory).accessibilityHidden(tab != .memory)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            HStack(spacing: 12) {
                ForEach(Tab.allCases, id: \.self) { item in
                    Button { tab = item } label: {
                        VStack(spacing: 4) {
                            Image(systemName: item.icon).font(.system(size: 22, weight: .medium))
                            Text(item.rawValue).font(.system(.caption).weight(.medium))
                                .lineLimit(1).minimumScaleFactor(0.8)
                        }
                        .frame(maxWidth: .infinity, minHeight: 54)
                        .foregroundStyle(tab == item ? theme.buttonText : theme.ink)
                        .background(tab == item ? theme.green : .clear, in: RoundedRectangle(cornerRadius: 18))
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
            .overlay(alignment: .top) { Rectangle().fill(theme.line).frame(height: 0.5) }
            .accessibilityElement(children: .contain).accessibilityIdentifier("hourTabBar")
        }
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
    var addTitle = "追加"
    var addIdentifier = ""
    var isAddEnabled = true
    var onAdd: (() -> Void)? = nil
    @State private var showingSettings = false

    var body: some View {
        HStack(spacing: 4) {
            Text("hour").font(.system(.title2, design: .rounded).weight(.bold)).tracking(4)
                .accessibilityIdentifier("hourLogo")
            Spacer(minLength: 12)
            if let onAdd {
                Button(action: onAdd) {
                    Image(systemName: "plus").font(.system(size: 22, weight: .regular))
                        .frame(minWidth: 44, minHeight: 44)
                }
                .disabled(!isAddEnabled)
                .accessibilityLabel(addTitle).accessibilityIdentifier(addIdentifier)
            }
            Button { showingSettings = true } label: {
                Image(systemName: "gearshape").font(.system(size: 21, weight: .regular))
                    .frame(minWidth: 44, minHeight: 44)
            }.accessibilityLabel("設定").accessibilityIdentifier("openSettings")
        }
        .foregroundStyle(theme.ink)
        .padding(.leading, 20).padding(.trailing, 12).padding(.vertical, 4)
        .background(theme.paper)
        .accessibilityElement(children: .contain).accessibilityIdentifier("hourHeader")
        .sheet(isPresented: $showingSettings) { SettingsView(presented: true) }
    }
}
