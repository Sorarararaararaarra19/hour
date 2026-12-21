import SwiftUI
import UniformTypeIdentifiers
import UIKit

struct SettingsView: View {
    @Environment(\.hourPalette) private var theme
    @Environment(\.hourTypography) private var typography
    @AppStorage("hour.theme", store: HourPreferences.defaults) private var themeIndex = 0
    @AppStorage("hour.dark", store: HourPreferences.defaults) private var dark = false
    @AppStorage("hour.font", store: HourPreferences.defaults) private var font = "標準"
    @AppStorage("hour.memoryLayout", store: HourPreferences.defaults) private var memoryLayout = "alternate"
    @AppStorage("hour.holidayTheme", store: HourPreferences.defaults) private var holidayTheme = false
    @AppStorage("hour.groupName", store: HourPreferences.defaults) private var groupName = "わたしたち"
    @AppStorage("hour.memberName", store: HourPreferences.defaults) private var memberName = "自分"
    @AppStorage("hour.tags", store: HourPreferences.defaults) private var tags = ""
    @AppStorage("hour.milestones", store: HourPreferences.defaults) private var milestones = ""
    @State private var icon: HourAppIcon = .standard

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
                        Text("左右交互（標準）").tag("alternate")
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
                        LabeledContent("予定のタグ", value: "\(tagCount) / 12")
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
                report("予定\(count.events)件、memory\(count.memories)件を追加しました。")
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
    @State private var tags = EventTag.defaults
    var body: some View {
        Form {
            ForEach($tags) { $tag in
                Section("タグ \(tag.id + 1)") {
                    TextField("名前", text: $tag.name)
                    TextField("絵文字", text: $tag.emoji)
                    ColorPicker("色", selection: Binding(get: { tag.color }, set: { color in
                        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
                        UIColor(color).getRed(&r, green: &g, blue: &b, alpha: &a)
                        tag.hex = UInt32(r * 255) << 16 | UInt32(g * 255) << 8 | UInt32(b * 255)
                    }), supportsOpacity: false)
                }
            }
        }.navigationTitle("予定のタグ")
            .onAppear { tags = EventTag.decode(tagsJSON) }
            .onChange(of: tags) { _, value in tagsJSON = EventTag.encode(value.map { tag in
                var result = tag; result.name = String(tag.name.prefix(24)); result.emoji = String(tag.emoji.prefix(1)); return result
            }) }
    }
}

struct MilestoneSettingsView: View {
    @AppStorage("hour.milestones", store: HourPreferences.defaults) private var json = ""
    @State private var rows: [Milestone] = []
    var body: some View {
        Form {
            ForEach($rows) { $row in
                Section {
                    TextField("名前", text: $row.title)
                    Picker("種類", selection: $row.birthday) { Text("記念日").tag(false); Text("誕生日").tag(true) }
                    DatePicker("起点の日付・生年月日", selection: $row.date, displayedComponents: .date)
                    Toggle("毎年繰り返す", isOn: $row.annual)
                    Picker("経過の表示", selection: $row.countMonths) { Text("日数").tag(false); Text("年・月").tag(true) }
                }
            }.onDelete { rows.remove(atOffsets: $0) }
            Button("記念日・誕生日を追加") { rows.append(Milestone(title: "", date: Date())) }
            Text("2月29日は、うるう年以外には2月28日に表示します。左へスワイプすると削除できます。")
                .font(.caption)
        }.navigationTitle("記念日・誕生日")
            .onAppear { rows = Milestone.decode(json) }
            .onChange(of: rows) { _, value in json = Milestone.encode(value.filter { !$0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) }
    }
}
