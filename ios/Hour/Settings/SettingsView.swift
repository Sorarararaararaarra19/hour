import SwiftUI
import UniformTypeIdentifiers
import UIKit
import UserNotifications

struct SettingsView: View {
    @EnvironmentObject private var cloud: HourCloudService
    var presented = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.hourPalette) private var theme
    @Environment(\.hourTypography) private var typography
    @AppStorage("hour.theme", store: HourPreferences.defaults) private var themeIndex = 0
    @AppStorage("hour.font", store: HourPreferences.defaults) private var font = "標準"
    @AppStorage("hour.firstWeekday", store: HourPreferences.defaults) private var firstWeekday = 2
    @AppStorage("hour.memoryLayout", store: HourPreferences.defaults) private var memoryLayout = "diary"
    @AppStorage("hour.tags", store: HourPreferences.defaults) private var tags = ""
    @AppStorage("hour.milestones", store: HourPreferences.defaults) private var milestones = ""
    var body: some View {
        NavigationStack {
            List {
                Section("見た目と操作") {
                    row("外観", icon: "paintpalette", value: "", identifier: "appearanceSettings") { AppearanceSettingsView() }
                    row("文字", icon: "textformat", value: typography.label, identifier: "fontSetting") { FontSettingsView(selection: $font) }
                    row("カレンダー表示", icon: "calendar", value: firstWeekday == 1 ? "日曜始まり" : "月曜始まり", identifier: "calendarSettings") { CalendarSettingsView() }
                    row("ウィジェット", icon: "square.grid.2x2", value: "", identifier: "widgetSettings") {
                        HourPage {
                            Text("ホーム画面を長押しして「ウィジェットを追加」を開き、hourを選びます。")
                            Text("今日の予定・予定と記念日・次の予定・記念日カウントダウン・memoryの写真・memoryの写真とメモから選べます。")
                        }.navigationTitle("ウィジェット")
                    }
                }
                Section("予定と記録") {
                    row("タグ", icon: "tag", value: "\(EventTag.decode(tags).filter { !$0.name.isEmpty }.count)件", identifier: "tagSettings") { TagSettingsView() }
                    row("記念日・誕生日", icon: "gift", value: "\(Milestone.decode(milestones).count)件", identifier: "milestoneSettings") { MilestoneSettingsView() }
                    row("memoryの表示", icon: "photo", value: memoryLayout == "compact" ? "一覧" : "日記", identifier: "memoryLayoutSettings") {
                        MemoryLayoutSettingsView(selection: $memoryLayout)
                    }
                    row("通知", icon: "bell", value: "", identifier: "notificationSettings") { NotificationSettingsView() }
                }
                Section("データと連携") {
                    row("iCloudと共有", icon: "icloud", value: cloud.enabled ? "接続中" : "オフ", identifier: "cloudSettings") { CloudSettingsView() }
                    row("バックアップと復元", icon: "arrow.up.doc", value: "", identifier: "backupSettings") { BackupSettingsView() }
                    row("連携サービス", icon: "link", value: "対応予定", identifier: "integrationSettings") { IntegrationSettingsView() }
                }
                Section {
                    row("このアプリについて", icon: "info.circle", value: "", identifier: "aboutSettings") { AboutSettingsView() }
                    Text("hour \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "") (\(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""))")
                        .font(typography.font(.caption)).foregroundStyle(theme.muted)
                }
            }
            .listStyle(.plain).scrollContentBackground(.hidden).background(theme.paper).foregroundStyle(theme.ink)
            .navigationTitle("設定").navigationBarTitleDisplayMode(.inline)
            .toolbar { if presented { ToolbarItem(placement: .cancellationAction) { Button("閉じる") { dismiss() } } } }
        }.hourAppearance().hourTextSize()
    }
    private func row<Destination: View>(_ title: String, icon: String, value: String, identifier: String,
                                        @ViewBuilder destination: () -> Destination) -> some View {
        NavigationLink(destination: destination()) {
            HStack(spacing: 14) {
                Image(systemName: icon).frame(width: 24).foregroundStyle(theme.ink)
                Text(title)
                Spacer(minLength: 4)
                if !value.isEmpty { Text(value).font(typography.font(.subheadline)).foregroundStyle(theme.muted) }
            }.frame(minHeight: 44)
        }.listRowBackground(theme.paper).accessibilityIdentifier(identifier)
    }
}

private struct CalendarSettingsView: View {
    @AppStorage("hour.holidayTheme", store: HourPreferences.defaults) private var holidayTheme = false
    @AppStorage("hour.firstWeekday", store: HourPreferences.defaults) private var firstWeekday = 2
    var body: some View {
        List {
            Section("週の始まり") {
                Picker("週の始まり", selection: $firstWeekday) {
                    Text("月曜日").tag(2)
                    Text("日曜日").tag(1)
                }.pickerStyle(.segmented).accessibilityIdentifier("firstWeekdayPicker")
                WeekStartPreview(firstWeekday: firstWeekday)
            }

            Toggle("休日にテーマカラーを使う", isOn: $holidayTheme)
            Text("通常は土曜を青、日曜・祝日を赤で表示します。")
                .font(.footnote).foregroundStyle(.secondary)
            DisclosureGroup("祝日の表示について") {
                Text("2026〜2050年を表示します。正式発表前の日付には見込みを含みます。")
            }
        }.listStyle(.plain).navigationTitle("カレンダー表示")
    }
}
private struct NotificationSettingsView: View {
    @EnvironmentObject private var notifications: HourNotificationService
    @EnvironmentObject private var store: EventStore
    @Environment(\.openURL) private var openURL
    @AppStorage("hour.notificationsEnabled", store: HourPreferences.defaults) private var enabled = false
    @AppStorage("hour.notificationMinutes", store: HourPreferences.defaults) private var minutes = 10
    @State private var requesting = false
    var body: some View {
        List {
            Toggle("通知を受け取る", isOn: $enabled).disabled(requesting).accessibilityIdentifier("notificationsEnabled")
            if enabled {
                Picker("通知するタイミング", selection: $minutes) {
                    ForEach(HourNotificationPlan.leadMinutes, id: \.self) { value in
                        Text(value == 0 ? "開始時刻" : "\(value)分前").tag(value)
                    }
                }
                if notifications.status == .notDetermined {
                    Button("iPhoneの通知を許可する") {
                        requesting = true
                        Task {
                            _ = await notifications.requestPermission()
                            requesting = false
                            notifications.refresh(events: store.loadError == nil ? store.events : [],
                                                  enabled: enabled, minutes: minutes)
                        }
                    }.disabled(requesting)
                } else if notifications.status == .denied {
                    Button("iPhoneの設定を開く") { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } }
                    Text("iPhone側で通知が許可されていません。")
                }
                Text("時刻付きの予定は選んだタイミング、終日の予定は当日の9:00に通知します。記念日・誕生日の通知は今後対応します。")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Text("アプリ全体で一括設定します。直近90日以内・最大60件を予約し、アプリを開いたときや予定を変更したときに更新します。")
                .font(.footnote).foregroundStyle(.secondary)
            if let message = notifications.errorMessage { Text(message).foregroundStyle(.red) }
        }.listStyle(.plain).navigationTitle("通知")
    }
}
private struct IntegrationSettingsView: View {
    var body: some View {
        List {
            planned("アカウント", "別の端末でも同じアカウントで使えるようにします。")
            planned("招待", "招待リンクから相手が参加できます。")
            planned("端末間同期", "Wish・予定・memoryを相手や別の端末と共有します。")
            planned("外部カレンダー連携", "Appleカレンダー・Googleカレンダーとの連携を準備します。")
        }.listStyle(.plain).navigationTitle("連携サービス")
    }
    private func planned(_ title: String, _ detail: String) -> some View {
        NavigationLink {
            HourPage { Text("対応予定").font(.headline); Text(detail) }.navigationTitle(title)
        } label: { LabeledContent(title, value: "対応予定") }.accessibilityIdentifier("planned-" + title)
    }
}
private struct AboutSettingsView: View {
    @AppStorage("hour.groupName", store: HourPreferences.defaults) private var groupName = "わたしたち"
    @AppStorage("hour.memberName", store: HourPreferences.defaults) private var memberName = "自分"
    var body: some View {
        List {
            NavigationLink("プロフィール") {
                List {
                    TextField("グループ名", text: $groupName).accessibilityIdentifier("groupName")
                        .onChange(of: groupName) { _, value in if value.count > 40 { groupName = String(value.prefix(40)) } }
                    TextField("自分の名前", text: $memberName)
                        .onChange(of: memberName) { _, value in if value.count > 24 { memberName = String(value.prefix(24)) } }
                }.listStyle(.plain).navigationTitle("プロフィール")
            }
            NavigationLink("ご意見・ご要望") {
                HourPage {
                    Text("端末・OS・発生した画面・操作手順をご記入ください。")
                    Link("メールを作成", destination: URL(string: "mailto:hamaya.ara@gmail.com?subject=hour%20iOS")!)
                    Text("メールアプリで内容を確認してから送信できます。")
                }.navigationTitle("ご意見・ご要望")
            }
            NavigationLink("保存データについて") {
                HourPage {
                    Text("予定・メモ・写真はアプリ内、表示設定はこの端末内に保存されます。アプリを削除するとデータは失われます。「バックアップと復元」からファイルに保存できます。")
                    Text("写真は選択した画像をコピーして保存し、元の写真は変更しません。")
                    Text("場所検索では検索語をAppleの地図サービスへ送信します。「現在地から探す」を選ぶと、許可後に現在地を検索の基準として使用します。現在地は保存しません。")
                    Text("地図で開くと、選んだ地図サービスへ場所の情報が送信されます。")
                }.navigationTitle("保存データについて")
            }
            NavigationLink("利用規約・プライバシー・販売情報") {
                HourPage {
                    Text("iOS版の正式文書は整備予定です。Web版の規約案をそのままiOS版へ適用するものではありません。")
                    Text("この試作版にはアカウント登録・課金・端末間同期はありません。")
                }.navigationTitle("アプリ情報")
            }
        }.listStyle(.plain).navigationTitle("このアプリについて")
    }
}

private struct BackupSettingsView: View {
    @EnvironmentObject private var store: EventStore
    @Environment(\.hourPalette) private var theme
    @State private var exportDocument: BackupDocument?
    @State private var showingExporter = false
    @State private var showingImporter = false
    @State private var showingResult = false
    @State private var resultMessage = ""

    var body: some View {
        List {
            Section {
                Button("バックアップを書き出す") {
                    do {
                        exportDocument = BackupDocument(data: try store.backupData())
                        showingExporter = true
                    } catch { report("書き出せませんでした。\(error.localizedDescription)") }
                }
                Button("ファイルから復元する") { showingImporter = true }
            } footer: {
                Text("予定・memoryのメモと写真を書き出せます。復元では端末にない項目を追加し、すでにある項目は端末側の内容を残します。バックアップには写真やメモが含まれるため、保存先を確認してください。")
            }
            .disabled(store.loadError != nil)
            .listRowBackground(theme.white)
            if let error = store.loadError {
                Section { Text(error).foregroundStyle(theme.rust) }
            }
        }
        .scrollContentBackground(.hidden).background(theme.paper)
        .listStyle(.plain).navigationTitle("バックアップと復元").navigationBarTitleDisplayMode(.inline)
        .fileExporter(isPresented: $showingExporter, document: exportDocument, contentType: .binaryPropertyList,
                      defaultFilename: "hour-backup") { result in
            exportDocument = nil
            switch result {
            case .success: report("バックアップを保存しました。")
            case .failure(let error): report("書き出せませんでした。\(error.localizedDescription)")
            }
        }
        .fileImporter(isPresented: $showingImporter, allowedContentTypes: [.propertyList]) { result in
            do {
                let url = try result.get()
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                let count = try store.restore(LibraryBackup.read(from: url))
                report("予定\(count.events)件、memory\(count.memories)件、Wish\(count.wishes)件を追加しました。")
            } catch { report("復元できませんでした。\(error.localizedDescription)") }
        }
        .alert("バックアップと復元", isPresented: $showingResult) {
            Button("OK", role: .cancel) { }
        } message: { Text(resultMessage) }
    }

    private func report(_ message: String) {
        resultMessage = message
        showingResult = true
    }
}

private struct BackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.binaryPropertyList] }
    let data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw LibraryError.invalidBackup }
        self.data = data
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

struct TagSettingsView: View {
    @Environment(\.hourPalette) private var theme
    @AppStorage("hour.tags", store: HourPreferences.defaults) private var tagsJSON = ""
    @AppStorage("hour.nextTagID", store: HourPreferences.defaults) private var nextID = 12
    @State private var tags = EventTag.defaults
    @State private var visibleIDs: [Int] = []
    @State private var newName = ""
    @State private var editingColor: ColorTarget?
    private struct ColorTarget: Identifiable { let id: Int }
    var body: some View {
        List {
            ForEach(visibleIDs, id: \.self) { id in
                HStack(spacing: 12) {
                    TextField("タグ名", text: Binding(get: { tags.first { $0.id == id }?.name ?? "" }, set: { value in
                        if let index = tags.firstIndex(where: { $0.id == id }) { tags[index].name = String(value.prefix(40)) }
                    }))
                    Button { editingColor = ColorTarget(id: id) } label: {
                        RoundedRectangle(cornerRadius: 6)
                            .fill(tags.first(where: { $0.id == id })?.color ?? theme.green)
                            .frame(width: 28, height: 28).frame(width: 44, height: 44)
                    }.buttonStyle(.plain).accessibilityLabel("タグの色")
                        .accessibilityIdentifier("tagColor-\(id)")
                        .accessibilityValue(String(format: "%06X", tags.first { $0.id == id }?.hex ?? 0))
                }.frame(minHeight: 44).listRowBackground(theme.paper)
            }
            .onDelete { offsets in
                let deleted = offsets.map { visibleIDs[$0] }
                tags.removeAll { deleted.contains($0.id) }; visibleIDs.remove(atOffsets: offsets)
            }
            .onMove { offsets, destination in
                visibleIDs.move(fromOffsets: offsets, toOffset: destination)
                let hidden = tags.filter { !visibleIDs.contains($0.id) }
                tags = visibleIDs.compactMap { id in tags.first { $0.id == id } } + hidden
            }
            Section("タグを追加") {
                TextField("新しいタグ名", text: $newName).accessibilityIdentifier("newTagName")
                Button("タグを追加") {
                    let name = String(newName.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40))
                    let id = max(nextID, (tags.map(\.id).max() ?? -1) + 1)
                    tags.append(EventTag(id: id, name: name, hex: HourColorPalette.swatches[id % 16].hex))
                    visibleIDs.append(id); nextID = id + 1; newName = ""
                }.disabled(newName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .listStyle(.plain).scrollContentBackground(.hidden).background(theme.paper)
        .navigationTitle("タグ").navigationBarTitleDisplayMode(.inline)
        .toolbar { EditButton() }
        .onAppear {
            tags = EventTag.decode(tagsJSON)
            if visibleIDs.isEmpty { visibleIDs = tags.filter { !$0.name.isEmpty }.map(\.id) }
            nextID = max(nextID, (tags.map(\.id).max() ?? -1) + 1)
        }
        .onChange(of: tags) { _, value in tagsJSON = EventTag.encode(value) }
        .sheet(item: $editingColor) { target in
            NavigationStack {
                HourColorPickerView(title: "タグの色", selection: Binding(get: {
                    tags.first { $0.id == target.id }?.hex ?? 0x4e6184
                }, set: { value in
                    if let index = tags.firstIndex(where: { $0.id == target.id }) { tags[index].hex = value }
                }), tagName: tags.first { $0.id == target.id }?.name ?? "タグ")
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("キャンセル") { editingColor = nil } } }
            }.hourAppearance()
        }
    }
}

struct MilestoneSettingsView: View {
    @AppStorage("hour.milestones", store: HourPreferences.defaults) private var json = ""
    @State private var rows: [Milestone] = []
    @State private var editing: Milestone?
    var body: some View {
        List {
            milestoneSection(birthday: true)
            milestoneSection(birthday: false)
            Text("月末の日付がない月は、その月の最終日に表示します。左へスワイプすると削除できます。")
                .font(.caption)
        }.navigationTitle("記念日・誕生日")
            .onAppear { rows = Milestone.decode(json) }
            .onChange(of: rows) { _, value in json = Milestone.encode(value.filter { !$0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) }
            .sheet(item: $editing) { item in
                MilestoneEditorView(item: item) { value in
                    if let index = rows.firstIndex(where: { $0.id == value.id }) { rows[index] = value }
                    else { rows.append(value) }
                }
            }
    }
    private func milestoneSection(birthday: Bool) -> some View {
        let group = rows.filter { $0.birthday == birthday }.sorted { $0.date < $1.date }
        return Section {
            ForEach(group) { row in
                Button { editing = row } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(row.title).font(.headline)
                        Text(HourDateText.date(row.date, includeYear: true)).font(.subheadline).foregroundStyle(.secondary)
                        if !row.birthday {
                            Text(row.frequency?.rawValue ?? (row.annual ? "毎年（以前の設定）" : "初回のみ（以前の設定）"))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }.padding(.vertical, 8).frame(maxWidth: .infinity, alignment: .leading)
                }.buttonStyle(.plain).accessibilityIdentifier("milestone-" + row.id.uuidString)
            }.onDelete { offsets in
                let ids = Set(offsets.map { group[$0].id })
                rows.removeAll { ids.contains($0.id) }
            }
            Button(birthday ? "誕生日を追加" : "記念日を追加") {
                editing = Milestone(title: "", date: Date(), birthday: birthday, frequency: .yearly)
            }.accessibilityIdentifier(birthday ? "addBirthday" : "addMilestone")
        } header: {
            HStack {
                Text(birthday ? "🎂 誕生日" : "🎈 記念日")
                Spacer()
                Text("\(group.count)件")
            }
        }
    }

}

struct MilestoneEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.hourPalette) private var theme
    @State var item: Milestone
    let onSave: (Milestone) -> Void
    private let calendar = MonthCalendar.gregorian()

    var body: some View {
        NavigationStack {
            List {
                Section {
                    TextField("名前", text: $item.title).accessibilityIdentifier("milestoneTitle")
                    Picker("種類", selection: $item.birthday) { Text("記念日").tag(false); Text("誕生日").tag(true) }
                    DatePicker(item.birthday ? "生年月日" : "はじまりの日", selection: $item.date, displayedComponents: .date)
                }
                if !item.birthday {
                    Section("表示する頻度") {
                        Picker("表示する頻度", selection: Binding(get: { item.frequency ?? .yearly }, set: { item.frequency = $0 })) {
                            ForEach(Milestone.Frequency.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }.pickerStyle(.segmented)
                        if item.frequency == .monthly {
                            Picker("毎月の表示", selection: $item.countMonths) {
                                Text("日数（○日目）").tag(false)
                                Text("○ヶ月").tag(true)
                            }.pickerStyle(.segmented)
                        } else { LabeledContent("表示形式", value: "○周年") }
                    }
                }
                Section("カレンダーでの表示例") {
                    let preview = previewDate
                    Text(HourDateText.date(preview, includeYear: true, calendar: calendar))
                    MilestoneLabel(title: item.caption(on: preview, calendar: calendar))
                        .font(.headline)
                        .foregroundStyle(theme.green)
                        .accessibilityIdentifier("milestonePreviewCaption")
                }
            }
            .listStyle(.plain).scrollContentBackground(.hidden)
            .navigationTitle("記念日・誕生日を編集").navigationBarTitleDisplayMode(.inline)
            .onAppear { if item.frequency == nil { item.frequency = .yearly } }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("キャンセル") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        item.title = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
                        item.annual = true
                        onSave(item)
                        dismiss()
                    }.disabled(item.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || item.title.count > 100)
                }
            }
        }.hourAppearance()
    }

    private var previewDate: Date {
        let start = max(calendar.startOfDay(for: Date()), calendar.startOfDay(for: item.date))
        for offset in 0...366 {
            if let day = calendar.date(byAdding: .day, value: offset, to: start), item.occurs(on: day, calendar: calendar) { return day }
        }
        return item.date
    }
}
