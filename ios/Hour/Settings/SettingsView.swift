import SwiftUI
import UniformTypeIdentifiers
import UIKit

struct SettingsView: View {
    var presented = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.hourPalette) private var theme
    @Environment(\.hourTypography) private var typography
    @AppStorage("hour.theme", store: HourPreferences.defaults) private var themeIndex = 0
    @AppStorage("hour.dark", store: HourPreferences.defaults) private var dark = false
    @AppStorage("hour.font", store: HourPreferences.defaults) private var font = "標準"
    @AppStorage("hour.memoryLayout", store: HourPreferences.defaults) private var memoryLayout = "diary"
    @AppStorage("hour.holidayTheme", store: HourPreferences.defaults) private var holidayTheme = false
    @AppStorage("hour.groupName", store: HourPreferences.defaults) private var groupName = "わたしたち"
    @AppStorage("hour.memberName", store: HourPreferences.defaults) private var memberName = "自分"
    @AppStorage("hour.tags", store: HourPreferences.defaults) private var tags = ""
    @AppStorage("hour.milestones", store: HourPreferences.defaults) private var milestones = ""
    @State private var icon: HourAppIcon = .standard
    @AppStorage("hour.notificationsEnabled", store: HourPreferences.defaults) private var notificationsEnabled = false

    private var themeName: String {
        let themes = HourPalette.themes
        return themes[themes.indices.contains(themeIndex) ? themeIndex : 0].0
    }

    private var tagCount: Int { EventTag.decode(tags).filter { !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.count }

    var body: some View {
        NavigationStack {
            Form {
                Section("外観") {
                    NavigationLink {
                        IconSettingsView(applied: $icon)
                    } label: {
                        LabeledContent("アプリアイコン") {
                            HStack(spacing: 6) {
                                Image(icon.previewName).resizable().frame(width: 25, height: 25)
                                    .clipShape(RoundedRectangle(cornerRadius: 5)).accessibilityHidden(true)
                                Text(icon.label)
                            }
                        }
                    }
                    NavigationLink {
                        FontSettingsView(selection: $font)
                    } label: {
                        LabeledContent("フォント", value: typography.label)
                    }.accessibilityIdentifier("fontSetting")
                    NavigationLink("ウィジェット") {
                        Form {
                            Text("ホーム画面を長押しして「ウィジェットを追加」を開き、hourを選びます。")
                            Text("今日の予定・予定と記念日・次の予定・記念日カウントダウン・memoryの写真・memoryの写真とメモから選べます。")
                        }.navigationTitle("ウィジェット")
                    }.accessibilityIdentifier("widgetSettings")
                    NavigationLink {
                        ThemeSettingsView(selection: $themeIndex)
                    } label: {
                        LabeledContent("カラーテーマ") {
                            HStack(spacing: 6) {
                                Circle().fill(theme.green).frame(width: 12, height: 12).accessibilityHidden(true)
                                Text(themeName)
                            }
                        }
                    }.accessibilityIdentifier("themeSetting")
                    Toggle("ダークモード", isOn: $dark).accessibilityIdentifier("darkMode")
                }.listRowBackground(theme.white)
                Section("memory") {
                    Picker("表示レイアウト", selection: $memoryLayout) {
                        Text("写真と日記（標準）").tag("diary")
                        Text("左右交互").tag("alternate")
                        Text("コンパクト一覧").tag("compact")
                    }.accessibilityIdentifier("memoryLayout")
                    NavigationLink("バックアップと復元") { BackupSettingsView() }
                        .accessibilityIdentifier("backupSettings")
                }.listRowBackground(theme.white)
                Section("カレンダー") {
                    NavigationLink { MilestoneSettingsView() } label: {
                        LabeledContent("記念日・誕生日", value: "\(Milestone.decode(milestones).count)件")
                    }
                    Toggle(isOn: $holidayTheme) {
                        VStack(alignment: .leading) {
                            Text("休日の色")
                            Text(holidayTheme ? "テーマカラー" : "土曜は青・日祝は赤")
                                .font(typography.font(.caption)).foregroundStyle(theme.muted)
                            Text("祝日は2026〜2050年を表示します。正式発表前の日付には見込みを含みます。")
                                .font(typography.font(.caption)).foregroundStyle(theme.muted)
                        }
                    }
                    NavigationLink { TagSettingsView() } label: {
                        LabeledContent("タグ", value: "\(tagCount)件")
                    }.accessibilityIdentifier("tagSettings")
                    NavigationLink("通知") {
                        Form {
                            Toggle("通知を受け取る", isOn: $notificationsEnabled)
                            Text("アプリ全体の通知をまとめて設定します。通知配信は準備中です。")
                        }.navigationTitle("通知")
                    }
                    plannedSetting("外部カレンダー連携", detail: "選んだ外部カレンダーの予定を取り込みます。")
                }.listRowBackground(theme.white)
                Section("グループ") {
                    DisclosureGroup {
                        TextField("グループ名", text: $groupName).accessibilityIdentifier("groupName")
                            .onChange(of: groupName) { _, value in if value.count > 40 { groupName = String(value.prefix(40)) } }
                        TextField("自分の名前", text: $memberName)
                            .onChange(of: memberName) { _, value in if value.count > 24 { memberName = String(value.prefix(24)) } }
                    } label: {
                        LabeledContent("グループ管理", value: groupName.isEmpty ? "わたしたち" : groupName)
                    }
                    plannedSetting("アカウント", detail: "アカウントを作って、別の端末でも同じアカウントで使えます。")
                    plannedSetting("招待", detail: "招待リンクから相手がグループに参加できます。")
                    plannedSetting("端末間同期", detail: "予定とmemoryをグループのメンバーや別の端末と同期します。")
                }.listRowBackground(theme.white)
                Section("サポート・アプリ情報") {
                    NavigationLink("ご意見・ご要望") {
                        Form {
                            Text("端末・OS・発生した画面・操作手順をご記入ください。")
                            Link("メールを作成", destination: URL(string: "mailto:hamaya.ara@gmail.com?subject=hour%20iOS")!)
                            Text("メールアプリで内容を確認してから送信できます。")
                        }.navigationTitle("ご意見・ご要望")
                    }
                    NavigationLink("保存データについて") {
                        Form {
                            Text("予定・メモ・写真はこのアプリ内、表示設定はこの端末内に保存されます。アプリを削除するとアプリ内のデータは失われます。予定・メモ・写真は「バックアップと復元」からファイルに保存できます。")
                            Text("写真選択では選んだ画像をアプリ内にコピーします。元の写真は変更しません。")
                            Text("予定の場所を検索すると、入力した検索語がAppleの地図サービスに送信されます。")
                            Text("地図で開くと、選んだ地図サービスに場所の情報が送信されます。")
                        }.navigationTitle("保存データについて")
                    }
                    NavigationLink("利用規約・プライバシー・販売情報") {
                        Form {
                            Text("iOS版の正式文書は整備予定です。Web版の規約案は無料Web版を対象としており、そのままiOS版へ適用するものではありません。")
                            Text("この試作版にはアカウント登録・課金・端末間同期はありません。")
                        }.navigationTitle("アプリ情報")
                    }
                    Text("hour \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "") (\(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""))")
                        .font(typography.font(.caption)).foregroundStyle(theme.muted)
                }.listRowBackground(theme.white)
            }
            .scrollContentBackground(.hidden).background(theme.paper).foregroundStyle(theme.ink)
            .navigationTitle("設定").navigationBarTitleDisplayMode(.inline)
            .toolbar { if presented { ToolbarItem(placement: .cancellationAction) { Button("閉じる") { dismiss() } } } }
        }
        .onAppear { icon = HourAppIcon.allCases.first { $0.systemName == UIApplication.shared.alternateIconName } ?? .standard }
    }

    private func plannedSetting(_ title: String, detail: String) -> some View {
        NavigationLink {
            Form {
                Section("対応予定") { Text(detail) }
            }.navigationTitle(title)
        } label: {
            LabeledContent(title, value: "対応予定")
        }.accessibilityIdentifier("planned-\(title)")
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
        Form {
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
        .navigationTitle("バックアップと復元").navigationBarTitleDisplayMode(.inline)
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
    @AppStorage("hour.tags", store: HourPreferences.defaults) private var tagsJSON = ""
    @AppStorage("hour.nextTagID", store: HourPreferences.defaults) private var nextID = 12
    @State private var tags = EventTag.defaults
    @State private var newName = ""
    var body: some View {
        Form {
            Section {
                Text("WishとCalendarで同じタグを使います。色はタグ名の右から変更できます。")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            ForEach($tags) { $tag in
                HStack(spacing: 12) {
                    TextField("タグ名", text: $tag.name)
                    ColorPicker("タグの色", selection: Binding(get: { tag.color }, set: { tag.setColor($0) }), supportsOpacity: false)
                        .labelsHidden().accessibilityLabel("\(tag.name.isEmpty ? "タグ" : tag.name)の色")
                        .accessibilityIdentifier("tagColor-\(tag.id)")
                }
            }.onDelete { tags.remove(atOffsets: $0) }
                .onMove { tags.move(fromOffsets: $0, toOffset: $1) }
            Section("タグを追加") {
                TextField("新しいタグ名", text: $newName).accessibilityIdentifier("newTagName")
                Button("タグを追加") {
                    let name = String(newName.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40))
                    let id = max(nextID, (tags.map(\.id).max() ?? -1) + 1)
                    tags.append(EventTag(id: id, name: name, hex: EventTag.defaults[id % EventTag.defaults.count].hex))
                    nextID = id + 1
                    newName = ""
                }.disabled(newName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }.navigationTitle("タグ")
            .toolbar { EditButton() }
            .onAppear {
                tags = EventTag.decode(tagsJSON)
                nextID = max(nextID, (tags.map(\.id).max() ?? -1) + 1)
            }
            .onChange(of: tags) { _, value in tagsJSON = EventTag.encode(value.map { tag in
                var result = tag; result.name = String(tag.name.prefix(40)); result.emoji = String(tag.emoji.prefix(1)); return result
            }) }
    }
}

struct MilestoneSettingsView: View {
    @AppStorage("hour.milestones", store: HourPreferences.defaults) private var json = ""
    @State private var rows: [Milestone] = []
    @State private var editing: Milestone?
    var body: some View {
        List {
            ForEach(rows) { row in
                Button { editing = row } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(row.title).font(.headline)
                        Text(row.date.formatted(date: .abbreviated, time: .omitted)).font(.caption)
                        if !row.birthday {
                            Text(row.frequency?.rawValue ?? (row.annual ? "毎年（以前の設定）" : "初回のみ（以前の設定）"))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }.padding(.vertical, 4)
                }.buttonStyle(.plain)
            }.onDelete { rows.remove(atOffsets: $0) }
            Button("記念日・誕生日を追加") { editing = Milestone(title: "", date: Date(), frequency: .yearly) }
                .accessibilityIdentifier("addMilestone")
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
}

struct MilestoneEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @State var item: Milestone
    let onSave: (Milestone) -> Void
    private let calendar = MonthCalendar.gregorian()

    var body: some View {
        NavigationStack {
            Form {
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
                                Text("経過日数").tag(false)
                                Text("○ヶ月").tag(true)
                            }.pickerStyle(.segmented)
                        } else { LabeledContent("表示形式", value: "○周年") }
                    }
                }
                Section("カレンダーでの表示例") {
                    let preview = previewDate
                    Text(preview.formatted(date: .abbreviated, time: .omitted))
                    Text(item.caption(on: preview, calendar: calendar)).font(.headline)
                }
            }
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
        }
    }

    private var previewDate: Date {
        let start = max(calendar.startOfDay(for: Date()), calendar.startOfDay(for: item.date))
        for offset in 0...366 {
            if let day = calendar.date(byAdding: .day, value: offset, to: start), item.occurs(on: day, calendar: calendar) { return day }
        }
        return item.date
    }
}
