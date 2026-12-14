import SwiftUI

struct SettingsView: View {
    @Environment(\.hourPalette) private var theme
    @AppStorage("hour.theme", store: HourPreferences.defaults) private var themeIndex = 0
    @AppStorage("hour.dark", store: HourPreferences.defaults) private var dark = false
    @AppStorage("hour.font", store: HourPreferences.defaults) private var font = "標準"
    @AppStorage("hour.memoryLayout", store: HourPreferences.defaults) private var memoryLayout = "alternate"
    @AppStorage("hour.holidayTheme", store: HourPreferences.defaults) private var holidayTheme = false
    @AppStorage("hour.groupName", store: HourPreferences.defaults) private var groupName = "わたしたち"
    @AppStorage("hour.memberName", store: HourPreferences.defaults) private var memberName = "自分"
    private let planned = ["アカウント", "招待", "端末間同期", "写真のバックアップ・復元", "外部カレンダー連携", "ウィジェット"]

    var body: some View {
        NavigationStack {
            Form {
                Section("外観") {
                    NavigationLink("カラーテーマ") {
                        Form {
                            Picker("カラーテーマ", selection: $themeIndex) {
                                ForEach(HourPalette.themes.indices, id: \.self) { index in
                                    Label {
                                        Text(HourPalette.themes[index].0)
                                    } icon: { Circle().fill(HourPalette(index: index).green).frame(width: 16, height: 16) }.tag(index)
                                }
                            }.pickerStyle(.inline)
                        }.navigationTitle("カラーテーマ")
                    }
                    Toggle("ダークモード", isOn: $dark).accessibilityIdentifier("darkMode")
                    Picker("フォント", selection: $font) {
                        ForEach(["標準", "丸ゴシック", "明朝", "等幅"], id: \.self) { Text($0) }
                    }
                    Text("iOSのシステムフォントを使用します。Web版の配信フォントとは異なります。")
                        .font(.caption).foregroundStyle(theme.muted)
                    NavigationLink("アプリアイコン") {
                        VStack(spacing: 20) {
                            Image(systemName: "calendar").font(.system(size: 64))
                            Text("現在は標準アイコンです。ホーム画面のアイコン変更は対応予定です。")
                        }.padding().navigationTitle("アプリアイコン")
                    }
                }
                Section("memory") {
                    Picker("表示レイアウト", selection: $memoryLayout) {
                        Text("左右交互（標準）").tag("alternate")
                        Text("コンパクト一覧").tag("compact")
                    }.accessibilityIdentifier("memoryLayout")
                }
                Section("カレンダー") {
                    NavigationLink("記念日・誕生日") { MilestoneSettingsView() }
                    Toggle("休日の色をテーマカラーに合わせる", isOn: $holidayTheme)
                    NavigationLink("予定のタグ") { TagSettingsView() }
                }
                Section("グループ") {
                    TextField("グループ名", text: $groupName).accessibilityIdentifier("groupName")
                        .onChange(of: groupName) { _, value in if value.count > 40 { groupName = String(value.prefix(40)) } }
                    TextField("自分の名前", text: $memberName)
                        .onChange(of: memberName) { _, value in if value.count > 24 { memberName = String(value.prefix(24)) } }
                    Text("名前はこの端末内だけで使われます。メンバー追加と複数グループの管理は対応予定です。")
                        .font(.caption).foregroundStyle(theme.muted)
                }
                Section("対応予定") {
                    ForEach(planned, id: \.self) { item in
                        NavigationLink {
                            VStack(alignment: .leading, spacing: 16) {
                                Text(item).font(.title2.bold())
                                Text("対応予定です。現在の試作版では、予定・記録・写真をこの端末内に保存します。")
                            }.padding().navigationTitle(item)
                        } label: {
                            HStack { Text(item); Spacer(); Text("対応予定").font(.caption).foregroundStyle(theme.muted) }
                        }
                    }
                }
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
                            Text("この版では場所検索や外部サービスへの送信を行いません。")
                        }.navigationTitle("保存データについて")
                    }
                    NavigationLink("利用規約・プライバシー・販売情報") {
                        Form {
                            Text("iOS版の正式文書は整備予定です。Web版の規約案は無料Web版を対象としており、そのままiOS版へ適用するものではありません。")
                            Text("この試作版にはアカウント登録・課金・端末間同期はありません。")
                        }.navigationTitle("アプリ情報")
                    }
                    Text("hour \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "") (\(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""))")
                        .font(.caption).foregroundStyle(theme.muted)
                }
            }
            .scrollContentBackground(.hidden).background(theme.paper).foregroundStyle(theme.ink)
            .navigationTitle("設定").navigationBarTitleDisplayMode(.inline)
        }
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
