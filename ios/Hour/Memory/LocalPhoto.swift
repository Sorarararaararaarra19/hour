import SwiftUI
import UIKit

struct LocalPhoto: View {
    @Environment(\.hourPalette) private var theme
    let url: URL?
    @State private var image: UIImage?
    var body: some View {
        Group {
            if let image { Image(uiImage: image).resizable().scaledToFit().accessibilityLabel("思い出の写真") }
            else { Label("写真を読み込めません", systemImage: "photo").font(.caption).foregroundStyle(theme.muted) }
        }
        .task(id: url) {
            image = url.flatMap { UIImage(contentsOfFile: $0.path) }
        }
    }
}
