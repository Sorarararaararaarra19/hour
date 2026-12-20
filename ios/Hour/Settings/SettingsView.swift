import SwiftUI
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
                    plannedSetting("ウィジェット", detail: "ホーム画面で今日の予定や次の記念日を確認できます。")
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
                    plannedSetting("写真のバックアップ", detail: "memoryに登録した写真を保存先にバックアップします。")
                    plannedSetting("機種変更時の復元", detail: "新しい端末で保存済みの写真と記録を復元します。")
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
                            Text("予定・メモ・写真はこのアプリ内、表示設定はこの端末内に保存されます。アプリを削除すると保存データも失われます。独自のバックアップ・復元・同期は未実装です。")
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
