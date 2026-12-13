# hour iOS 試作

SwiftUI / iOS 17.0以上 / Xcode 15以上。外部パッケージ、サーバー、APIキーは不要です。

## 使い方

1. このブランチをMacに取得し、`ios/Hour.xcodeproj` をXcodeで開きます。
2. `Hour` schemeとiPhoneシミュレータを選び、Runします。
3. 実機ではHour targetのSigning & Capabilitiesで自分のApple Developer Teamを選び、Bundle Identifierを自分用の一意な値に変更します。自動署名を有効にします。Team IDや証明書はリポジトリに含めていません。

WindowsにはXcode/iOS SDKがないため、ここでiOSアプリのビルド・シミュレータ実行・署名はできません。Apple Developer Programへの加入状況とは別に、MacのXcodeまたはmacOSビルド環境が必要です。

## 初回の実装範囲

- 下部のCalendar・memory・設定の3タブ。
- 日曜始まりの月表示、前月/翌月/今日への移動、選択日の予定一覧、予定のある日のドット。
- 「予定を追加」から、かんたん入力または予定名・開始日時・終了日時の詳細入力。
- `明日11–13時 ランチ` → **入力時点の端末日付の翌日、11:00〜13:00、ランチ**。保存前にプレビューします。選択中の日付を「明日」の基準にはしません。
- 今日・明日・明後日、全角数字、`11:30–13:45時`、ハイフン・波線も対応。範囲・予定名の不備は保存を止めて表示します。同日内の時間範囲が対象で、日をまたぐ予定は詳細入力を使います。
- Application Support/hour/events-v1.jsonへのバージョン付きJSON保存。書き込み成功後に一覧更新。読み込み失敗時は元データを保護し、追加を停止。書き込み失敗時は入力画面に残ってエラーを表示。
- memory・設定は入口のみ。招待・同期・課金・写真投稿・予定の編集/削除・繰り返し・終日・祝日判定・通知・Web版データ移行はこの試作の対象外です。

保存データはアプリ専用領域にあり、アプリ再起動後も読み込みます。アンインストール時には失われます。端末のタイムゾーンに従って日時を表示します。サーバー同期はありません。OSの端末バックアップ設定は別途適用されます。

## Web版との対応

参照元: `main` commit `538fb7360958e036e5c2ca6e5456aedf5dc37d1e` の `index.html` / `app.js` / `style.css`。
参照時点のリポジトリには `dist/` はなく、Web版は直下に配置されています。既存の全ファイルを保持し、`ios/` だけを追加します。

生成り `#f7f6f1`、白 `#fffefa`、文字 `#222921`、深緑 `#31483a`、線 `#dedfd5`、選択色 `#e8eee4`、自分の予定 `#52755e` を採用。右上の「わたしたち」・自分のアイコン、角丸の月パネル、選択日の予定、下部の追加ボタンと3タブを踏襲しています。フォントはiOSのシステムフォントです。Webの選択可能なテーマ/フォントは未移植です。

## 確認

Windowsでの静的確認:

```sh
node ios/Scripts/validate-project.mjs
```

MacでのCoreロジックテスト（Foundationのみ）:

```sh
cd ios
swift test
```

Macでのアプリとテストのビルド:

```sh
xcodebuild -list -project ios/Hour.xcodeproj
xcodebuild -project ios/Hour.xcodeproj -scheme Hour -sdk iphonesimulator -configuration Debug CODE_SIGNING_ALLOWED=NO build
xcodebuild -project ios/Hour.xcodeproj -scheme Hour -showdestinations
# 上で確認したシミュレータのIDを指定
xcodebuild -project ios/Hour.xcodeproj -scheme Hour -destination 'platform=iOS Simulator,id=<SIMULATOR-UUID>' CODE_SIGNING_ALLOWED=NO test
```

HourCoreTestsは、指定の自然文入力、年越し・閏日・夏時間、全角数字/区切り文字、不正入力、4/5/6週の月、日跨ぎ予定の終了境界、JSON再読み込み・破損・未知バージョン・書き込み失敗を対象にします。WindowsではSwift/Xcodeが未導入のため実行していません。静的検査はSwiftの型検査やビルド成功を保証しません。

Mac/実機の残確認:

1. 上記build/testを実行してSwiftの型検査・リンク・XCTestを確認。
2. 3タブ切替、月移動、選択、今日、追加・キャンセルを確認。
3. `明日11–13時 ランチ` のプレビューと保存後の日付/時間/予定名を確認。
4. アプリを強制終了して再起動し、予定が残ることを確認。詳細入力での複数日予定も確認。
5. 小型iPhone・大きな文字・VoiceOver・キーボード表示中の操作を確認。
6. Developer Team / Bundle IDを設定し、実機署名・インストール・再起動を確認。

参考: [Apple DatePicker](https://developer.apple.com/documentation/swiftui/datepicker)、[Apple Application Support](https://developer.apple.com/documentation/foundation/url/applicationsupportdirectory)。
