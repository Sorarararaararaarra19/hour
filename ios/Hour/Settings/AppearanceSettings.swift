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
            Section {
                ForEach(HourTypography.systemNames, id: \.self) { id in
                    option(id)
                }
            }.listRowBackground(theme.white)
            Section("文字の大きさ") {
                HStack {
                    Text("小").font(.caption)
                    Slider(value: Binding(get: { Double(textAdjustment) }, set: { textAdjustment = Int($0) }), in: -1...2, step: 1)
                        .accessibilityLabel("文字の大きさ").accessibilityIdentifier("textSizeAdjustment")
                    Text("大").font(.title3)
                }
                Text("端末の文字サイズに合わせて調整します。")
                    .font(.footnote).foregroundStyle(theme.muted)
            }
            Section("ライセンス") {
                NavigationLink("フォントのライセンス") {
                    List(HourTypography.webFonts) { font in
                        NavigationLink(font.name) {
                            let suffix = font.id == "KosugiMaru" ? "-LICENSE" : "-OFL"
                            let url = Bundle.main.url(forResource: font.id + suffix, withExtension: "txt", subdirectory: "Fonts")
                            ScrollView {
                                Text(verbatim: url.flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? "ライセンスを読み込めません。")
                                    .font(.footnote).textSelection(.enabled).padding(16)
                            }.navigationTitle(font.name)
                        }
                    }.navigationTitle("フォントのライセンス")
                }
            }.listRowBackground(theme.white)
        }
        .scrollContentBackground(.hidden).background(theme.paper)
        .listStyle(.plain).navigationTitle("文字")
    }

    private func option(_ id: String) -> some View {
        let typography = HourTypography(id: id)
        return Button { selection = id } label: {
            HStack {
                VStack(alignment: .leading, spacing: 5) {
                    Text(typography.label).foregroundStyle(theme.ink)
                    Text("12月30日 11:00 ランチ")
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

    var id: String { rawValue }
    var systemName: String? { self == .standard ? nil : "AppIcon" + rawValue }
    var previewName: String { "IconPreview" + rawValue }
    var label: String {
        switch self {
        case .standard: "標準"
        case .forest: "フォレスト"
        case .rose: "ローズ"
        case .blue: "ブルー"
        case .orange: "オレンジ"
        case .lavender: "ライラック"
        case .teal: "ティール"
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
                ForEach(HourAppIcon.allCases) { icon in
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
                    }.accessibilityAddTraits(icon == applied ? .isSelected : [])
                    .disabled(updating || !UIApplication.shared.supportsAlternateIcons)
                }
            } header: {
                Text("ホーム画面のアイコン")
            } footer: {
                Text("カレンダーの背景と丸の配色を選べます。")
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
