import SwiftUI
import UIKit
import CoreText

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
    static let themes: [(String, UInt32, UInt32)] = [
        ("hourネイビー", 0x4e6184, 0xb4c5e6), ("ローズ", 0xa03458, 0xf3a2bf),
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
    var paper: Color { adaptive(0xf5f6f8, 0x151c2a) }
    var white: Color { adaptive(0xffffff, 0x202b3e) }
    var ink: Color { adaptive(0x202d46, 0xeaf0fa) }
    var muted: Color { adaptive(0x5d6b81, 0xb5c1d5) }
    var line: Color { adaptive(0xdce2ec, 0x3d4b63) }
    var green: Color {
        let theme = Self.themes.indices.contains(index) ? Self.themes[index] : Self.themes[0]
        return adaptive(theme.1, theme.2)
    }
    var wash: Color { adaptive(0xe8edf6, 0x2c3a53) }
    var rust: Color { adaptive(0x9b4c38, 0xf0a28d) }
    var member: Color { green }
    var blue: Color { adaptive(0x54748b, 0x9ac8ff) }
    var buttonText: Color { adaptive(0xffffff, 0x172238) }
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
    struct WebFont: Identifiable {
        let id: String
        let name: String
    }
    static let webFonts = [
        WebFont(id: "NotoSansJP", name: "Noto Sans JP"),
        WebFont(id: "BIZUDPGothic", name: "BIZ UDPゴシック"),
        WebFont(id: "MPLUS1p", name: "M PLUS 1p"),
        WebFont(id: "ZenKakuGothicNew", name: "Zen Kaku Gothic New"),
        WebFont(id: "MPLUSRounded1c", name: "M PLUS Rounded 1c"),
        WebFont(id: "ZenMaruGothic", name: "Zen Maru Gothic"),
        WebFont(id: "KosugiMaru", name: "Kosugi Maru"),
        WebFont(id: "NotoSerifJP", name: "Noto Serif JP"),
        WebFont(id: "ShipporiMincho", name: "Shippori Mincho"),
        WebFont(id: "KaiseiDecol", name: "Kaisei Decol")
    ]
    static let systemNames = ["標準", "丸ゴシック", "明朝", "等幅"]

    let id: String
    var label: String { Self.webFonts.first { $0.id == id }?.name ?? (Self.systemNames.contains(id) ? id : "標準") }
    var systemDesign: Font.Design {
        switch id {
        case "丸ゴシック": .rounded
        case "明朝": .serif
        case "等幅": .monospaced
        default: .default
        }
    }

    private static let registeredNames = NSCache<NSString, NSString>()

    var isAvailable: Bool { Self.systemNames.contains(id) || postScriptName != nil }

    private var postScriptName: String? {
        guard Self.webFonts.contains(where: { $0.id == id }) else { return nil }
        if let registered = Self.registeredNames.object(forKey: id as NSString) { return registered as String }
        guard let url = Bundle.main.url(forResource: id, withExtension: "ttf", subdirectory: "Fonts"),
              let descriptors = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor],
              let descriptor = descriptors.first,
              let name = CTFontDescriptorCopyAttribute(descriptor, kCTFontNameAttribute) as? String else { return nil }
        _ = CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        guard UIFont(name: name, size: 17) != nil else { return nil }
        Self.registeredNames.setObject(name as NSString, forKey: id as NSString)
        return name
    }

    func font(_ style: Font.TextStyle) -> Font {
        guard let postScriptName else { return .system(style, design: systemDesign) }
        let size: CGFloat
        switch style {
        case .title2: size = 22
        case .headline: return .custom(postScriptName, size: 17, relativeTo: style).weight(.semibold)
        case .subheadline: size = 15
        case .caption: size = 12
        case .caption2: size = 11
        default: size = 17
        }
        return .custom(postScriptName, size: size, relativeTo: style)
    }

    func noteFont(compatibleWith traits: UITraitCollection) -> UIFont {
        if let postScriptName, let font = UIFont(name: postScriptName, size: 17) {
            return UIFontMetrics(forTextStyle: .body).scaledFont(for: font, compatibleWith: traits)
        }
        let design: UIFontDescriptor.SystemDesign
        switch id {
        case "丸ゴシック": design = .rounded
        case "明朝": design = .serif
        case "等幅": design = .monospaced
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
    @AppStorage("hour.tags", store: HourPreferences.defaults) private var tagsJSON = ""
    @Binding var selection: Int
    var identifier: String
    var body: some View {
        Picker("タグ", selection: $selection) {
            Text("なし").tag(-1)
            ForEach(EventTag.decode(tagsJSON).filter { !$0.name.isEmpty || $0.id == selection }) { tag in
                Label {
                    Text(tag.label.isEmpty ? "タグ \(tag.id + 1)" : tag.label)
                } icon: {
                    Image(systemName: "circle.fill").foregroundStyle(tag.color)
                }
                .accessibilityLabel(tag.label.isEmpty ? "タグ \(tag.id + 1)" : tag.label)
                .tag(tag.id)
            }
            if selection >= 0, !EventTag.decode(tagsJSON).contains(where: { $0.id == selection }) {
                Text("削除されたタグ").tag(selection)
            }
        }.accessibilityIdentifier(identifier)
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
            HStack(spacing: 8) {
                TextField("場所", text: Binding(get: { name }, set: { value in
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
