import SwiftUI

enum HourTheme {
    // Matches the default forest palette in the existing Web style.css.
    static let paper = Color(hex: 0xf7f6f1)
    static let white = Color(hex: 0xfffefa)
    static let ink = Color(hex: 0x222921)
    static let muted = Color(hex: 0x596058)
    static let line = Color(hex: 0xdedfd5)
    static let green = Color(hex: 0x31483a)
    static let wash = Color(hex: 0xe8eee4)
    static let rust = Color(hex: 0x9b4c38)
    static let member = Color(hex: 0x52755e)
    static let blue = Color(hex: 0x54748b)
}

private extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double((hex >> 16) & 255) / 255,
                  green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255, opacity: 1)
    }
}

struct HourPrimaryButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.body.weight(.semibold))
            .frame(maxWidth: .infinity, minHeight: 48)
            .foregroundStyle(HourTheme.white)
            .background(HourTheme.green.opacity(configuration.isPressed ? 0.8 : 1), in: RoundedRectangle(cornerRadius: 7))
    }
}
