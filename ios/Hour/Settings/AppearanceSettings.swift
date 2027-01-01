import SwiftUI
import UIKit

struct AppearanceSettingsView: View {
    @Environment(\.hourPalette) private var theme
    @AppStorage("hour.appearance", store: HourPreferences.defaults) private var mode = ""
    @AppStorage("hour.dark", store: HourPreferences.defaults) private var legacyDark = false
    @AppStorage("hour.theme", store: HourPreferences.defaults) private var themeIndex = 0
    @State private var icon: HourAppIcon = .standard
    private var selectedMode: String { mode.isEmpty ? (legacyDark ? "dark" : "light") : mode }
    var body: some View {
        List {
            Section("表示モード") {
                modeOption("端末に合わせる", id: "system")
                modeOption("ライト", id: "light")
                modeOption("ダーク", id: "dark")
            }
            Section {
                NavigationLink { ThemeSettingsView(selection: $themeIndex) } label: {
                    HStack {
                        Text("テーマカラー"); Spacer()
                        Circle().fill(theme.green).frame(width: 18, height: 18)
                        Text(HourColorPalette.name(for: theme.accentHex)).foregroundStyle(theme.muted)
                    }.frame(minHeight: 44)
                }.accessibilityIdentifier("themeSetting")
                NavigationLink { IconSettingsView(applied: $icon) } label: {
                    LabeledContent("アプリアイコン", value: icon.label).frame(minHeight: 44)
                }
            }
        }.listStyle(.plain).scrollContentBackground(.hidden).background(theme.paper)
            .navigationTitle("外観").navigationBarTitleDisplayMode(.inline)
            .onAppear { icon = HourAppIcon.allCases.first { $0.systemName == UIApplication.shared.alternateIconName } ?? .standard }
    }
    private func modeOption(_ title: String, id: String) -> some View {
        Button { mode = id; if id != "system" { legacyDark = id == "dark" } } label: {
            HStack {
                Text(title).foregroundStyle(theme.ink); Spacer()
                if selectedMode == id { Image(systemName: "checkmark").foregroundStyle(theme.green) }
            }.frame(minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityIdentifier("appearance-" + id)
            .accessibilityAddTraits(selectedMode == id ? [.isSelected] : [])
            .listRowBackground(theme.paper)
    }
}

struct ThemeSettingsView: View {
    @Binding var selection: Int
    @AppStorage("hour.themeHex", store: HourPreferences.defaults) private var hex = -1
    var body: some View {
        HourColorPickerView(title: "テーマカラー", selection: Binding(get: {
            (0...0xffffff).contains(hex) ? UInt32(hex) : HourPalette(index: selection).accentHex
        }, set: { hex = Int($0) }))
    }
}

struct FontSettingsView: View {
    @Environment(\.hourPalette) private var theme
    @Binding var selection: String
    @AppStorage("hour.textSizeAdjustment", store: HourPreferences.defaults) private var textAdjustment = 0

    var body: some View {
        List {
            Section("プレビュー") {
                VStack(alignment: .leading, spacing: 10) {
                    Text("12月30日（水）").font(HourTypography(id: selection).font(.subheadline)).foregroundStyle(theme.muted)
                    Text("11:00  一緒にランチ").font(HourTypography(id: selection).font(.title3).weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                    Text("待ち合わせは、いつものお店で。")
                        .font(HourTypography(id: selection).font(.body)).fixedSize(horizontal: false, vertical: true)
                }.padding(.vertical, 12).frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .contain).accessibilityIdentifier("fontLivePreview")
            }.listRowBackground(theme.white)
            Section("文字の種類") {
                ForEach(HourTypography.systemNames, id: \.self) { id in option(id) }
            }.listRowBackground(theme.paper)
            Section("文字の大きさ") {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 4) { sizeOptions }
                    VStack(spacing: 4) { sizeOptions }
                }.accessibilityElement(children: .contain).accessibilityIdentifier("textSizeAdjustment")
                Text("端末の文字サイズを基準に調整します。変更は上のプレビューですぐに確認できます。")
                    .font(.footnote).foregroundStyle(theme.muted)
                Button("標準に戻す") { selection = "標準"; textAdjustment = 0 }
                    .accessibilityIdentifier("resetTypography")
            }.listRowBackground(theme.paper)

        }
        .scrollContentBackground(.hidden).background(theme.paper)
        .listStyle(.plain).navigationTitle("文字")
    }

    private var sizeOptions: some View {
        ForEach(Array(["小", "標準", "大", "特大"].enumerated()), id: \.offset) { index, title in
            let value = index - 1
            Button { textAdjustment = value } label: {
                Text(title).font(.subheadline.weight(.medium))
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .foregroundStyle(textAdjustment == value ? theme.buttonText : theme.ink)
                    .background(textAdjustment == value ? theme.green : theme.white, in: RoundedRectangle(cornerRadius: 8))
            }.buttonStyle(.plain).accessibilityIdentifier("textSize-\(value)")
                .accessibilityAddTraits(textAdjustment == value ? [.isSelected] : [])
        }
    }

    private func option(_ id: String) -> some View {
        let typography = HourTypography(id: id)
        return Button { selection = id } label: {
            HStack {
                VStack(alignment: .leading, spacing: 5) {
                    Text(typography.label).foregroundStyle(theme.ink)
                    Text("12月30日（水）11:00 ランチ")
                        .font(typography.font(.subheadline)).foregroundStyle(theme.muted)
                        .accessibilityHidden(true)
                }
                Spacer()
                if HourTypography(id: selection).resolvedID == id { Image(systemName: "checkmark").foregroundStyle(theme.green).accessibilityHidden(true) }
            }
        }
        .frame(minHeight: 64)
        .disabled(!typography.isAvailable)
        .accessibilityAddTraits(HourTypography(id: selection).resolvedID == id ? .isSelected : [])
        .accessibilityIdentifier("font-\(id)")
    }
}

enum HourAppIcon: String, CaseIterable, Identifiable {
    case standard = "Standard"
    case forest = "Forest"
    case rose = "Rose"
    case blue = "Blue"
    case orange = "Orange"
    case lavender = "Lavender"
    case teal = "Teal"
    case ivory = "Ivory"

    // Keep installed legacy alternate identifiers valid; offer only the four approved colors.
    static let selectable: [HourAppIcon] = [.standard, .rose, .blue, .ivory]

    var id: String { rawValue }
    var systemName: String? { self == .standard ? nil : "AppIcon" + rawValue }
    var previewName: String { "IconPreview" + rawValue }
    var label: String {
        switch self {
        case .standard: "フォレスト（標準）"
        case .forest: "フォレスト"
        case .rose: "ローズ"
        case .blue: "ネイビー"
        case .orange: "オレンジ"
        case .lavender: "ライラック"
        case .teal: "ティール"
        case .ivory: "アイボリー"
        }
    }
}

struct IconSettingsView: View {
    @Environment(\.hourPalette) private var theme
    @Binding var applied: HourAppIcon
    @State private var updating = false
    @State private var showError = false

    var body: some View {
        Form {
            Section {
                ForEach(HourAppIcon.selectable) { icon in
                    Button {
                        apply(icon)
                    } label: {
                        HStack(spacing: 12) {
                            Image(icon.previewName).resizable().frame(width: 44, height: 44)
                                .clipShape(RoundedRectangle(cornerRadius: 10)).accessibilityHidden(true)
                            Text(icon.label).foregroundStyle(theme.ink)
                            Spacer()
                            if icon == applied { Image(systemName: "checkmark").foregroundStyle(theme.green).accessibilityHidden(true) }
                        }
                    }.accessibilityIdentifier("appIcon-" + icon.rawValue).accessibilityAddTraits(icon == applied ? .isSelected : [])
                    .disabled(updating || !UIApplication.shared.supportsAlternateIcons)
                }
            } header: {
                Text("ホーム画面のアイコン")
            } footer: {
                Text("ホーム画面に表示するhourのアイコンを選べます。アプリ内のテーマカラーは変わりません。")
            }
            .listRowBackground(theme.white)
            if !UIApplication.shared.supportsAlternateIcons {
                Text("この実行環境ではホーム画面のアイコンを変更できません。")
                    .foregroundStyle(theme.muted)
            }
        }
        .scrollContentBackground(.hidden).background(theme.paper)
        .navigationTitle("アプリアイコン")
        .alert("アイコンを変更できませんでした", isPresented: $showError) {
            Button("閉じる", role: .cancel) { }
        }
    }

    private func apply(_ icon: HourAppIcon) {
        guard !updating, icon != applied else { return }
        updating = true
        Task { @MainActor in
            defer { updating = false }
            do {
                try await UIApplication.shared.setAlternateIconName(icon.systemName)
                applied = icon
            } catch {
                showError = true
            }
        }
    }
}

/// Artificial sample shown in settings; it never creates a saved memory.
struct MemoryLayoutSettingsView: View {
    @Environment(\.hourPalette) private var theme
    @Environment(\.hourTypography) private var typography
    @Binding var selection: String
    private var compact: Bool { selection == "compact" }

    var body: some View {
        List {
            Section("表示レイアウト") {
                layoutOption("日記", id: "diary", icon: "photo")
                layoutOption("一覧", id: "compact", icon: "list.bullet")
            }.listRowBackground(theme.paper)
            Section("プレビュー・架空のサンプル") {
                VStack(alignment: .leading, spacing: 12) {
                    Text("12月30日（水）").font(typography.font(.headline))
                    if compact {
                        HStack(alignment: .top, spacing: 12) {
                            samplePhoto(width: 72, height: 72)
                            sampleNote.lineLimit(2)
                        }
                    } else {
                        samplePhoto(height: 180)
                        sampleNote
                    }
                }.padding(.vertical, 8)
                    .accessibilityElement(children: .contain).accessibilityIdentifier("memoryLayoutPreview")
            }.listRowBackground(theme.white)
            Text(compact ? "写真を小さく並べ、メモは2行まで表示します。タップすると全文と写真を開けます。" : "写真とメモを大きく表示します。写真がない記録は、メモだけを表示します。")
                .font(.footnote).foregroundStyle(theme.muted)
        }.listStyle(.plain).scrollContentBackground(.hidden).background(theme.paper)
            .navigationTitle("memoryの表示").navigationBarTitleDisplayMode(.inline)
            .onAppear { if selection != "diary" && selection != "compact" { selection = "diary" } }
    }

    private static let sampleImage: UIImage? = Bundle.main.url(forResource: "sample-garden", withExtension: "png")
        .flatMap { UIImage(contentsOfFile: $0.path) }

    private func samplePhoto(width: CGFloat? = nil, height: CGFloat) -> some View {
        GeometryReader { geometry in
            Group {
                if let image = Self.sampleImage {
                    Image(uiImage: image).renderingMode(.original).resizable().scaledToFill()
                } else {
                    Color.clear
                }
            }.frame(width: geometry.size.width, height: height).clipped()
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("架空の公園の写真")
        .accessibilityIdentifier("memoryLayoutSamplePhoto")
    }
    private var sampleNote: some View {
        Text("公園をゆっくり散歩。次はお弁当を持って来たいね。")
            .font(typography.font(.body)).fixedSize(horizontal: false, vertical: true)
    }
    private func layoutOption(_ title: String, id: String, icon: String) -> some View {
        let selected = compact ? id == "compact" : id == "diary"
        return Button { selection = id } label: {
            HStack(spacing: 14) {
                Image(systemName: icon).frame(width: 28)
                Text(title)
                Spacer()
                if selected { Image(systemName: "checkmark").foregroundStyle(theme.green) }
            }.foregroundStyle(theme.ink).frame(minHeight: 52).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityIdentifier("memoryLayout-" + id)
            .accessibilityAddTraits(selected ? [.isSelected] : [])
    }
}

struct WeekStartPreview: View {
    @Environment(\.hourPalette) private var theme
    let firstWeekday: Int
    private var calendar: Calendar { MonthCalendar.gregorian(firstWeekday: firstWeekday) }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("2027年1月・プレビュー").font(.subheadline).foregroundStyle(theme.muted)
            let month = calendar.date(from: DateComponents(year: 2027, month: 1, day: 1))!
            let days = Array(MonthCalendar.days(in: month, calendar: calendar).prefix(14))
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 7), spacing: 10) {
                ForEach(MonthCalendar.weekdayLabels(calendar: calendar), id: \.self) { day in
                    Text(day).font(.caption).foregroundStyle(day == "日" ? theme.rust : day == "土" ? theme.blue : theme.muted)
                }
                ForEach(days, id: \.self) { day in
                    let inMonth = calendar.isDate(day, equalTo: month, toGranularity: .month)
                    Text(verbatim: String(calendar.component(.day, from: day)))
                        .font(.subheadline).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
                        .foregroundStyle(inMonth ? theme.ink : theme.muted)
                }
            }
        }.padding(.vertical, 12).accessibilityElement(children: .ignore)
            .accessibilityLabel("週始まりのプレビュー")
            .accessibilityValue(firstWeekday == 1 ? "日曜日から土曜日" : "月曜日から日曜日")
            .accessibilityIdentifier("weekStartPreview")
    }
}
