import SwiftUI
import UIKit

enum HourPreferences {
    static let defaults: UserDefaults = {
        #if DEBUG
        if ProcessInfo.processInfo.environment["HOUR_UI_TESTING"] == "1" {
            return UserDefaults(suiteName: "hour.ui-test-preferences")!
        }
        #endif
        return .standard
    }()
}

struct HourPalette {
    var index = 0
    var customHex: UInt32? = nil
    static let themes: [(String, UInt32, UInt32)] = [
        ("ネイビー", 0x4e6184, 0xb4c5e6), ("ローズ", 0xa03458, 0xf3a2bf),
        ("ブルー", 0x245c97, 0x9ac8ff), ("オレンジ", 0x9a4819, 0xffba8a),
        ("パープル", 0x684098, 0xd7b5ff), ("マスタード", 0x775910, 0xead080),
        ("ティール", 0x176c62, 0x92e0d2), ("ブラウン", 0x754c36, 0xdfb49d),
        ("ライラック", 0x774577, 0xecc0ed), ("インディゴ", 0x4854a0, 0xb3bfff),
        ("レッド", 0xa53436, 0xffa9a6), ("スレート", 0x4f5d6c, 0xbfcddc),
        ("フォレスト", 0x31483a, 0xa5cdb0)
    ]
    private func adaptive(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(UIColor { traits in UIColor(hex: traits.userInterfaceStyle == .dark ? dark : light) })
    }
    // Porcelain surfaces and navy ink from the approved iPhone mockup.
    var paper: Color { adaptive(0xfafaf8, 0x151c2a) }
    var white: Color { adaptive(0xffffff, 0x202b3e) }
    var ink: Color { adaptive(0x202d46, 0xeaf0fa) }
    var muted: Color { adaptive(0x5d6b81, 0xb5c1d5) }
    var line: Color { adaptive(0xdce2ec, 0x3d4b63) }
    var green: Color {
        if let customHex { return Color(UIColor(hex: customHex)) }
        let theme = Self.themes.indices.contains(index) ? Self.themes[index] : Self.themes[0]
        return adaptive(theme.1, theme.2)
    }
    var wash: Color { adaptive(0xe8edf6, 0x2c3a53) }
    var rust: Color { adaptive(0x9b4c38, 0xf0a28d) }
    var member: Color { green }
    var blue: Color { adaptive(0x54748b, 0x9ac8ff) }
    var buttonText: Color {
        if let customHex { return HourColorPalette.usesDarkText(on: customHex) ? .black : .white }
        return adaptive(0xffffff, 0x172238)
    }
    var accentHex: UInt32 { customHex ?? Self.themes[Self.themes.indices.contains(index) ? index : 0].1 }
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 255) / 255,
                  green: CGFloat((hex >> 8) & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
}

private struct HourPaletteKey: EnvironmentKey { static let defaultValue = HourPalette() }
extension EnvironmentValues {
    var hourPalette: HourPalette {
        get { self[HourPaletteKey.self] }
        set { self[HourPaletteKey.self] = newValue }
    }
}

struct HourTypography {
    static let systemNames = ["標準", "丸ゴシック", "明朝"]

    let id: String
    var label: String { resolvedID }
    var resolvedID: String {
        switch id {
        case "丸ゴシック", "MPLUSRounded1c", "ZenMaruGothic", "KosugiMaru": "丸ゴシック"
        case "明朝", "NotoSerifJP", "ShipporiMincho", "KaiseiDecol": "明朝"
        default: "標準"
        }
    }
    var systemDesign: Font.Design {
        switch resolvedID {
        case "丸ゴシック": .rounded
        case "明朝": .serif
        default: .default
        }
    }

    // Old stored names resolve to native designs; no font registration is needed.
    var isAvailable: Bool { Self.systemNames.contains(resolvedID) }

    func font(_ style: Font.TextStyle) -> Font {
        .system(style, design: systemDesign)
    }

    func noteFont(compatibleWith traits: UITraitCollection) -> UIFont {
        let design: UIFontDescriptor.SystemDesign
        switch resolvedID {
        case "丸ゴシック": design = .rounded
        case "明朝": design = .serif
        default: design = .default
        }
        let base = UIFont.preferredFont(forTextStyle: .body, compatibleWith: traits)
        return UIFont(descriptor: base.fontDescriptor.withDesign(design) ?? base.fontDescriptor, size: 0)
    }
}

private struct HourTypographyKey: EnvironmentKey { static let defaultValue = HourTypography(id: "標準") }
extension EnvironmentValues {
    var hourTypography: HourTypography {
        get { self[HourTypographyKey.self] }
        set { self[HourTypographyKey.self] = newValue }
    }
}

extension EventTag {
    var color: Color { Color(UIColor(hex: hex)) }
    mutating func setColor(_ color: Color) {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        guard UIColor(color).getRed(&red, green: &green, blue: &blue, alpha: &alpha) else { return }
        hex = UInt32((red * 255).rounded()) << 16 | UInt32((green * 255).rounded()) << 8 | UInt32((blue * 255).rounded())
    }
}

struct HourTagLabel: View {
    @Environment(\.hourPalette) private var theme
    let tag: EventTag
    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(tag.color).frame(width: 8, height: 8).accessibilityHidden(true)
            Text(tag.label.isEmpty ? "タグ \(tag.id + 1)" : tag.label).foregroundStyle(theme.ink)
        }
        .accessibilityElement(children: .combine)
    }
}

struct HourTagPicker: View {
    @Environment(\.hourPalette) private var theme
    @Environment(\.hourTypography) private var typography
    @AppStorage("hour.tags", store: HourPreferences.defaults) private var tagsJSON = ""
    @Binding var selection: Int
    var identifier: String
    private var tags: [EventTag] { EventTag.decode(tagsJSON).filter { !$0.name.isEmpty || $0.id == selection } }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("タグ").font(typography.font(.caption)).foregroundStyle(theme.muted)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 16) {
                    choice(nil)
                    ForEach(tags) { choice($0) }
                    if selection >= 0, !tags.contains(where: { $0.id == selection }) {
                        Text("削除されたタグ").foregroundStyle(theme.muted).font(typography.font(.caption))
                    }
                }
            }.accessibilityIdentifier(identifier)
        }
    }
    private func choice(_ tag: EventTag?) -> some View {
        let id = tag?.id ?? -1
        return Button { selection = id } label: {
            HStack(spacing: 6) {
                if let tag { RoundedRectangle(cornerRadius: 3).fill(tag.color).frame(width: 12, height: 12) }
                Text(tag.map { $0.label.isEmpty ? "タグ \($0.id + 1)" : $0.label } ?? "なし")
            }
            .font(typography.font(.subheadline).weight(selection == id ? .semibold : .regular))
            .foregroundStyle(theme.ink).frame(minHeight: 44)
            .background(theme.paper).contentShape(Rectangle())
            .overlay(alignment: .bottom) {
                Rectangle().fill(selection == id ? theme.green : .clear).frame(height: 2).allowsHitTesting(false)
            }
        }.buttonStyle(.plain)
            .accessibilityIdentifier(identifier + "-" + String(id))
            .accessibilityLabel(tag?.label ?? "なし")
            .accessibilityAddTraits(selection == id ? [.isSelected] : [])
    }
}

struct HourPlaceField: View {
    @Environment(\.hourPalette) private var theme
    @Binding var name: String
    @Binding var location: EventMapPlace?
    let fieldIdentifier: String
    let searchIdentifier: String
    let onSearch: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                Image(systemName: "mappin.and.ellipse").frame(width: 22).foregroundStyle(theme.muted)
                TextField("場所を追加", text: Binding(get: { name }, set: { value in
                    if name != value { location = nil }
                    name = value
                })).accessibilityIdentifier(fieldIdentifier)
                Button(action: onSearch) {
                    Image(systemName: "magnifyingglass").frame(minWidth: 44, minHeight: 44)
                }
                .buttonStyle(.borderless).accessibilityLabel("施設・住所を検索")
                .accessibilityIdentifier(searchIdentifier)
                if !name.isEmpty {
                    Button { name = ""; location = nil } label: {
                        Image(systemName: "xmark").font(.caption).frame(minWidth: 44, minHeight: 44)
                    }.buttonStyle(.borderless).accessibilityLabel("場所を外す")
                }
            }
            if let address = location?.address, !address.isEmpty, address != name {
                Text(address).font(.caption).foregroundStyle(theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

struct HourPrimaryButton: ButtonStyle {
    @Environment(\.hourPalette) private var theme
    @Environment(\.hourTypography) private var typography
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(typography.font(.body).weight(.semibold))
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 48)
            .foregroundStyle(theme.buttonText)
            .background(theme.green.opacity(configuration.isPressed ? 0.8 : 1), in: RoundedRectangle(cornerRadius: 8))
    }
}

struct HourRule: View {
    @Environment(\.hourPalette) private var theme
    var body: some View { Rectangle().fill(theme.line).frame(height: 0.5).accessibilityHidden(true) }
}

struct HourEmptyState: View {
    @Environment(\.hourPalette) private var theme
    @Environment(\.hourTypography) private var typography
    let title: String
    let detail: String
    let identifier: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(typography.font(.subheadline)).foregroundStyle(theme.ink)
            Text(detail).font(typography.font(.subheadline)).foregroundStyle(theme.muted)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 16)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier)
    }
}

struct HourSaveButtonStyle: ButtonStyle {
    @Environment(\.hourPalette) private var theme
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(.subheadline).weight(.semibold))
            .padding(.horizontal, 14).frame(minHeight: 36)
            .foregroundStyle(theme.buttonText)
            .background(theme.green, in: RoundedRectangle(cornerRadius: 8))
            .opacity(enabled ? (configuration.isPressed ? 0.75 : 1) : 0.4)
    }
}

struct HourPage<Content: View>: View {
    @Environment(\.hourPalette) private var theme
    @ViewBuilder var content: Content
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) { content }
                .padding(20).frame(maxWidth: 700).frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .accessibilityIdentifier("hourPageScroll")
        .background(theme.paper).foregroundStyle(theme.ink)
    }
}

struct HourAddButton: View {
    @Environment(\.hourPalette) private var theme
    let title: String
    let identifier: String
    var enabled = true
    let action: () -> Void
    var body: some View {
        HStack {
            Spacer()
            Button(action: action) {
                Image(systemName: "plus").font(.system(size: 26, weight: .medium))
                    .frame(width: 56, height: 56)
                    .foregroundStyle(theme.buttonText)
                    .background(theme.green, in: RoundedRectangle(cornerRadius: 12))
                    .contentShape(RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain).disabled(!enabled).opacity(enabled ? 1 : 0.5)
            .accessibilityLabel(title).accessibilityIdentifier(identifier)
        }
        .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 12)
        .background(theme.paper)
    }
}

struct HourColorPickerView: View {
    @Environment(\.hourPalette) private var theme
    @Environment(\.hourTypography) private var typography
    @Environment(\.dismiss) private var dismiss
    @Binding private var selection: UInt32
    @State private var draft: UInt32
    let title: String
    var tagName: String?

    init(title: String, selection: Binding<UInt32>, tagName: String? = nil) {
        self.title = title; self.tagName = tagName
        _selection = selection; _draft = State(initialValue: selection.wrappedValue)
    }
    var body: some View {
        HourPage {
            Text("プレビュー").font(typography.font(.caption)).foregroundStyle(theme.muted)
            let preview = HourPalette(customHex: draft)
            if let tagName {
                HourTagLabel(tag: EventTag(id: 0, name: tagName, hex: draft))
                    .font(typography.font(.headline))
                Text("ランチ").padding(12).frame(maxWidth: .infinity, alignment: .leading)
                    .background(preview.green.opacity(0.18), in: RoundedRectangle(cornerRadius: 4))
            } else {
                HStack(spacing: 12) {
                    Text("30").font(typography.font(.body)).frame(width: 36, height: 36)
                        .foregroundStyle(preview.buttonText).background(preview.green, in: Circle())
                    Text("11:00 ランチ").font(typography.font(.subheadline))
                    Spacer(minLength: 0)
                    Text("保存").font(typography.font(.subheadline).weight(.semibold)).padding(10)
                        .foregroundStyle(preview.buttonText).background(preview.green, in: RoundedRectangle(cornerRadius: 8))
                }
            }
            HourRule()
            Text("色を選ぶ").font(typography.font(.headline))
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 4), spacing: 12) {
                ForEach(HourColorPalette.swatches) { swatch in
                    Button { draft = swatch.hex } label: {
                        RoundedRectangle(cornerRadius: 8).fill(Color(UIColor(hex: swatch.hex)))
                            .frame(minHeight: 60)
                            .overlay {
                                if draft == swatch.hex {
                                    Image(systemName: "checkmark").font(.system(size: 24, weight: .semibold))
                                        .foregroundStyle(HourColorPalette.usesDarkText(on: swatch.hex) ? Color.black : .white)
                                }
                            }
                            .overlay { RoundedRectangle(cornerRadius: 8).stroke(theme.ink, lineWidth: draft == swatch.hex ? 2 : 0) }
                    }.buttonStyle(.plain)
                        .accessibilityLabel(swatch.name)
                        .accessibilityIdentifier("palette-" + String(format: "%06X", swatch.hex))
                        .accessibilityAddTraits(draft == swatch.hex ? [.isSelected] : [])
                }
            }
        }
        .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .confirmationAction) {
            Button("完了") { selection = draft; dismiss() }.accessibilityIdentifier("paletteComplete")
        } }
    }
}

/// Each presented navigation root observes preferences as well as the app root:
/// changing appearance must update an already-open sheet and all of its children.
private struct HourAppearanceModifier: ViewModifier {
    @AppStorage("hour.dark", store: HourPreferences.defaults) private var legacyDark = false
    @AppStorage("hour.appearance", store: HourPreferences.defaults) private var appearance = ""
    private var scheme: ColorScheme? {
        switch appearance {
        case "system": nil
        case "dark": .dark
        case "light": .light
        default: legacyDark ? .dark : .light
        }
    }
    func body(content: Content) -> some View {
        content.preferredColorScheme(scheme).transformEnvironment(\.colorScheme) { value in
            if let scheme { value = scheme }
        }
    }
}

extension View {
    func hourAppearance() -> some View { modifier(HourAppearanceModifier()) }
    func hourTextSize() -> some View { modifier(HourTextSizeModifier()) }
}

private struct HourBaseTextSizeKey: EnvironmentKey {
    static let defaultValue: DynamicTypeSize? = nil
}

extension EnvironmentValues {
    var hourBaseTextSize: DynamicTypeSize? {
        get { self[HourBaseTextSizeKey.self] }
        set { self[HourBaseTextSizeKey.self] = newValue }
    }
}

enum HourTextSizing {
    static func adjusted(_ size: DynamicTypeSize, by adjustment: Int) -> DynamicTypeSize {
        let values = DynamicTypeSize.allCases.sorted()
        guard let current = values.firstIndex(of: size) else { return size }
        return values[max(0, min(values.count - 1, current + max(-1, min(2, adjustment))))]
    }
}

private struct HourTextSizeModifier: ViewModifier {
    @AppStorage("hour.textSizeAdjustment", store: HourPreferences.defaults) private var adjustment = 0
    @Environment(\.dynamicTypeSize) private var inheritedSize
    @Environment(\.hourBaseTextSize) private var inheritedBase
    @State private var changedSystemSize: DynamicTypeSize?

    func body(content: Content) -> some View {
        // Sheets can retain the presentation-time environment. Observe the preference
        // locally as well, carrying the original system size to avoid applying twice.
        let base = changedSystemSize ?? inheritedBase ?? inheritedSize
        return content
            .environment(\.hourBaseTextSize, base)
            .dynamicTypeSize(HourTextSizing.adjusted(base, by: adjustment))
            .onReceive(NotificationCenter.default.publisher(for: UIContentSizeCategory.didChangeNotification)) { note in
                let value = note.userInfo?[UIContentSizeCategory.newValueUserInfoKey]
                let raw = (value as? UIContentSizeCategory)?.rawValue ?? (value as? String)
                if let raw, let size = DynamicTypeSize.allCases.first(where: { $0.hourContentSize.rawValue == raw }) {
                    changedSystemSize = size
                }
            }
    }
}

extension DynamicTypeSize {
    var hourContentSize: UIContentSizeCategory {
        switch self {
        case .xSmall: .extraSmall
        case .small: .small
        case .medium: .medium
        case .large: .large
        case .xLarge: .extraLarge
        case .xxLarge: .extraExtraLarge
        case .xxxLarge: .extraExtraExtraLarge
        case .accessibility1: .accessibilityMedium
        case .accessibility2: .accessibilityLarge
        case .accessibility3: .accessibilityExtraLarge
        case .accessibility4: .accessibilityExtraExtraLarge
        case .accessibility5: .accessibilityExtraExtraExtraLarge
        default: .large
        }
    }
}
