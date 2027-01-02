import SwiftUI
import UIKit
import UserNotifications
import CloudKit

@main
struct HourApp: App {
    @UIApplicationDelegateAdaptor(HourCloudAppDelegate.self) private var cloudAppDelegate
    @StateObject private var store = EventStore()
    @StateObject private var cloud = HourCloudService()
    @StateObject private var cloudInvitations = HourCloudInvitations.shared
    @StateObject private var notifications = HourNotificationService()
    @AppStorage("hour.notificationsEnabled", store: HourPreferences.defaults) private var notificationsEnabled = false
    @AppStorage("hour.notificationMinutes", store: HourPreferences.defaults) private var notificationMinutes = 10
    @AppStorage("hour.theme", store: HourPreferences.defaults) private var themeIndex = 0
    @AppStorage("hour.dark", store: HourPreferences.defaults) private var dark = false
    @AppStorage("hour.themeHex", store: HourPreferences.defaults) private var themeHex = -1
    @AppStorage("hour.appearance", store: HourPreferences.defaults) private var appearance = ""
    @AppStorage("hour.font", store: HourPreferences.defaults) private var font = "標準"
    @AppStorage("hour.milestones", store: HourPreferences.defaults) private var milestones = ""
    @AppStorage("hour.tags", store: HourPreferences.defaults) private var tags = ""
    @AppStorage("hour.memberName", store: HourPreferences.defaults) private var memberName = "自分"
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
                .environmentObject(cloud)
                .environmentObject(notifications)
                .environment(\.hourPalette, palette)
                .tint(palette.green)
                .hourAppearance()
                .hourTextSize()
                .environment(\.hourTypography, typography)
                .font(typography.font(.body))
                .environment(\.locale, Locale(identifier: "ja_JP"))
                .environment(\.calendar, MonthCalendar.gregorian(firstWeekday: firstWeekday))
                .onChange(of: store.library, initial: true) { _, _ in updateWidgets(); updateNotifications(); cloud.schedule(store: store) }
                .onChange(of: notificationsEnabled) { _, _ in updateNotifications() }
                .onChange(of: notificationMinutes) { _, _ in updateNotifications() }
                .onChange(of: themeIndex) { _, _ in updateWidgets() }
                .onChange(of: themeHex) { _, _ in updateWidgets() }
                .onChange(of: appearance) { _, _ in updateWidgets() }
                .onChange(of: dark) { _, _ in updateWidgets() }
                .onChange(of: milestones) { _, _ in updateWidgets(); cloud.schedule(store: store) }
                .onChange(of: tags) { _, _ in cloud.schedule(store: store) }
                .onChange(of: memberName) { _, _ in cloud.schedule(store: store) }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { updateWidgets(); updateNotifications(); cloud.schedule(store: store) }
                }
                .onReceive(NotificationCenter.default.publisher(for: .CKAccountChanged)) { _ in cloud.accountChanged() }
                .onReceive(cloudInvitations.$pending) { metadata in cloud.invitation = metadata }
                .alert("hourの共有招待", isPresented: Binding(get: { cloud.invitation != nil }, set: { if !$0 { cloud.invitation = nil } })) {
                    Button("受け取る") { Task { await cloud.acceptInvitation(store: store) } }
                    Button("キャンセル", role: .cancel) { cloud.invitation = nil }
                } message: {
                    Text("相手の記録を閲覧専用で受け取ります。自分の予定・写真は、この操作では相手へ送信しません。")
                }
        }
    }

    private func updateNotifications() {
        notifications.refresh(events: store.loadError == nil ? store.events : [],
                              enabled: notificationsEnabled, minutes: notificationMinutes)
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

@MainActor
final class HourNotificationService: ObservableObject {
    @Published private(set) var status: UNAuthorizationStatus = .notDetermined
    @Published private(set) var scheduledCount = 0
    @Published private(set) var errorMessage: String?
    private var work: Task<Void, Never>?
    private let center = UNUserNotificationCenter.current()

    func requestPermission() async -> Bool {
        do {
            let allowed = try await center.requestAuthorization(options: [.alert, .sound])
            status = await center.notificationSettings().authorizationStatus
            return allowed
        } catch {
            errorMessage = "通知の許可を確認できませんでした。\(error.localizedDescription)"
            return false
        }
    }

    func refresh(events: [HourEvent], enabled: Bool, minutes: Int) {
        // Automated UI fixtures must never prompt or schedule real reminders.
        #if DEBUG
        if ProcessInfo.processInfo.environment["HOUR_UI_TESTING"] == "1" { return }
        #endif
        let previous = work
        previous?.cancel()
        work = Task {
            // Serialize system writes, including an add already in flight,
            // so a rapid off/edit/on cannot leave an obsolete reminder behind.
            await previous?.value
            guard !Task.isCancelled else { return }
            status = await center.notificationSettings().authorizationStatus
            guard !Task.isCancelled else { return }
            let permitted = status == .authorized || status == .provisional || status == .ephemeral
            let calendar = MonthCalendar.gregorian()
            let plan = HourNotificationPlan.items(events: events, enabled: enabled && permitted,
                                                  minutes: minutes, now: Date(), calendar: calendar)
            let pending = await center.pendingNotificationRequests()
            guard !Task.isCancelled else { return }
            let wanted = Set(plan.map(\.id))
            let obsolete = pending.map(\.identifier).filter { $0.hasPrefix(HourNotificationPlan.prefix) && !wanted.contains($0) }
            center.removePendingNotificationRequests(withIdentifiers: obsolete)
            errorMessage = nil
            scheduledCount = 0
            for item in plan {
                guard !Task.isCancelled else { return }
                let content = UNMutableNotificationContent()
                content.title = item.title
                content.body = "予定を確認しましょう。"
                content.sound = .default
                var date = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: item.fireDate)
                date.timeZone = calendar.timeZone
                let trigger = UNCalendarNotificationTrigger(dateMatching: date, repeats: false)
                do {
                    try await center.add(UNNotificationRequest(identifier: item.id, content: content, trigger: trigger))
                    scheduledCount += 1
                } catch {
                    errorMessage = "通知を予約できませんでした。アプリを開き直して再試行できます。"
                }
            }
        }
    }
}
