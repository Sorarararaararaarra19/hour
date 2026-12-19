import SwiftUI
import UIKit

struct ThemeSettingsView: View {
    @Environment(\.hourTypography) private var typography
    @Binding var selection: Int
    private let dayNames = ["日", "月", "火", "水", "木", "金", "土"]

    var body: some View {
        let palette = HourPalette(index: selection)
        Form {
            Section("プレビュー") {
                VStack(alignment: .leading, spacing: 12) {
                    Text("12月").font(typography.font(.headline))
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 7)) {
                        ForEach(dayNames, id: \.self) { day in
                            Text(day).font(typography.font(.caption)).lineLimit(1).minimumScaleFactor(0.5)
                        }
                        ForEach(6...12, id: \.self) { day in
                            Text(verbatim: String(day))
                                .font(typography.font(.body)).lineLimit(1).minimumScaleFactor(0.4)
                                .frame(maxWidth: .infinity, minHeight: 32)
                                .foregroundStyle(day == 11 ? palette.buttonText : palette.ink)
                                .background(day == 11 ? palette.green : .clear, in: RoundedRectangle(cornerRadius: 5))
                        }
                    }
                    Label("12:00 一緒にランチ", systemImage: "circle.fill")
                        .font(typography.font(.subheadline)).foregroundStyle(palette.green)
                }
                .foregroundStyle(palette.ink)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("カレンダーと予定のプレビュー")
                .accessibilityIdentifier("themePreview")
            }.listRowBackground(palette.white)
            Section("カラーテーマ") {
                Picker("カラーテーマ", selection: $selection) {
                    ForEach(HourPalette.themes.indices, id: \.self) { index in
                        Label {
                            Text(HourPalette.themes[index].0)
                        } icon: {
                            Circle().fill(HourPalette(index: index).green).frame(width: 16, height: 16)
                        }.tag(index)
                    }
                }.pickerStyle(.inline)
            }.listRowBackground(palette.white)
        }
        .scrollContentBackground(.hidden).background(palette.paper)
        .navigationTitle("カラーテーマ")
    }
}

struct FontSettingsView: View {
    @Environment(\.hourPalette) private var theme
    @Binding var selection: String

    var body: some View {
        Form {
            Section("Web版のフォント") {
                ForEach(HourTypography.webFonts) { font in option(font.id) }
            }.listRowBackground(theme.white)
            Section("システムフォント") {
                ForEach(HourTypography.systemNames, id: \.self) { option($0) }
            }.listRowBackground(theme.white)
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
        .navigationTitle("フォント")
    }

    private func option(_ id: String) -> some View {
        let typography = HourTypography(id: id)
        return Button { selection = id } label: {
            HStack {
                VStack(alignment: .leading, spacing: 5) {
                    Text(typography.label).foregroundStyle(theme.ink)
                    Text("12/12  09:00 一緒にランチ")
                        .font(typography.font(.subheadline)).foregroundStyle(theme.muted)
                        .accessibilityHidden(true)
                }
                Spacer()
                if selection == id { Image(systemName: "checkmark").foregroundStyle(theme.green).accessibilityHidden(true) }
            }
        }
        .disabled(!typography.isAvailable)
        .accessibilityAddTraits(selection == id ? .isSelected : [])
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
