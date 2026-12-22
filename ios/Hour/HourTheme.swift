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
        ("フォレスト", 0x31483a, 0xa5cdb0), ("ローズ", 0xa03458, 0xf3a2bf),
        ("ブルー", 0x245c97, 0x9ac8ff), ("オレンジ", 0x9a4819, 0xffba8a),
        ("パープル", 0x684098, 0xd7b5ff), ("マスタード", 0x775910, 0xead080),
        ("ティール", 0x176c62, 0x92e0d2), ("ブラウン", 0x754c36, 0xdfb49d),
        ("ライラック", 0x774577, 0xecc0ed), ("インディゴ", 0x4854a0, 0xb3bfff),
        ("レッド", 0xa53436, 0xffa9a6), ("スレート", 0x4f5d6c, 0xbfcddc)
    ]
    private func adaptive(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(UIColor { traits in UIColor(hex: traits.userInterfaceStyle == .dark ? dark : light) })
    }
    // Matches the default forest palette in the existing Web style.css.
    var paper: Color { adaptive(0xf7f6f1, 0x171a19) }
    var white: Color { adaptive(0xfffefa, 0x212624) }
    var ink: Color { adaptive(0x222921, 0xedf2ee) }
    var muted: Color { adaptive(0x596058, 0xaab7ae) }
    var line: Color { adaptive(0xdedfd5, 0x3d4842) }
    var green: Color {
        let theme = Self.themes.indices.contains(index) ? Self.themes[index] : Self.themes[0]
        return adaptive(theme.1, theme.2)
    }
    var wash: Color { adaptive(0xe8eee4, 0x2b332e) }
    var rust: Color { adaptive(0x9b4c38, 0xf0a28d) }
    var member: Color { green }
    var blue: Color { adaptive(0x54748b, 0x9ac8ff) }
    var buttonText: Color { adaptive(0xfffefa, 0x14201a) }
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

struct EventTag: Codable, Identifiable, Equatable {
    var id: Int
    var name: String
    var emoji: String = ""
    var hex: UInt32
    var label: String { [emoji, name].filter { !$0.isEmpty }.joined(separator: " ") }
    var color: Color { Color(UIColor(hex: hex)) }
    static let defaults: [EventTag] = {
        let colors: [UInt32] = [0x41834e,0xc45078,0x347db0,0xc66a24,0x8057ad,0xb28b18,0x238a83,0x936147,0xad66a1,0x596fc1,0xd35449,0x687078]
        let names = ["家族","","お出かけ","","","","","","","仕事","","その他"]
        return colors.indices.map { EventTag(id: $0, name: names[$0], hex: colors[$0]) }
    }()
    static func decode(_ value: String) -> [EventTag] {
        guard let data = value.data(using: .utf8), let tags = try? JSONDecoder().decode([EventTag].self, from: data),
              tags.count == 12, Set(tags.map(\.id)) == Set(0..<12) else { return defaults }
        return tags.sorted { $0.id < $1.id }
    }
    static func encode(_ tags: [EventTag]) -> String {
        (try? JSONEncoder().encode(tags)).flatMap { String(data: $0, encoding: .utf8) } ?? ""
    }
}

struct HourPrimaryButton: ButtonStyle {
    @Environment(\.hourPalette) private var theme
    @Environment(\.hourTypography) private var typography
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(typography.font(.body).weight(.semibold))
            .frame(maxWidth: .infinity, minHeight: 48)
            .foregroundStyle(theme.buttonText)
            .background(theme.green.opacity(configuration.isPressed ? 0.8 : 1), in: RoundedRectangle(cornerRadius: 7))
    }
}
