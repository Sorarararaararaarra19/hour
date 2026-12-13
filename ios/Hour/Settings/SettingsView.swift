import SwiftUI

struct SettingsView: View {
    private let planned = ["アカウント", "招待", "端末間同期", "写真のバックアップ・復元", "外部カレンダー連携", "ウィジェット"]
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text("設定").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                VStack(spacing: 0) {
                    ForEach(planned, id: \.self) { item in
                        HStack {
                            Text(item)
                            Spacer()
                            Text("対応予定").font(.caption).foregroundStyle(HourTheme.muted)
                        }.padding(16)
                            .overlay(alignment: .bottom) { Rectangle().fill(HourTheme.line).frame(height: 0.5) }
                    }
                }
                .background(HourTheme.white, in: RoundedRectangle(cornerRadius: 12))
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay { RoundedRectangle(cornerRadius: 12).stroke(HourTheme.line) }
                Text("hour iOS 試作版\n予定・メモ・写真は、この端末内に保存されます。\n初回のみ、架空のサンプル予定と日記が入っています。")
                    .font(.subheadline).foregroundStyle(HourTheme.muted).lineSpacing(5)
                Text("アプリを削除すると、アプリ内の保存データも削除されます。")
                    .font(.caption).foregroundStyle(HourTheme.muted)
            }.padding(16).frame(maxWidth: 700).frame(maxWidth: .infinity)
        }.background(HourTheme.paper).foregroundStyle(HourTheme.ink)
    }
}
