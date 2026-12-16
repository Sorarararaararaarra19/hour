# hour iOS 試作版
> **未配布の追加移植:** 現在の作業ツリーには外観・設定・memory・予定詳細・日/週表示と日付省略の修正を追加しています。以下は初回試作の説明です。最新の変更範囲、残る差分、未実行の検証は [WEB-PORT.md](WEB-PORT.md) を参照してください。


SwiftUI / iOS 17.0以上 / Xcode 15以上。開くプロジェクトは **ios/Hour.xcodeproj**、スキームは **Hour** です。外部パッケージやAPIキーは不要です。

## 実装した範囲

- Calendar・memory・設定の3タブ。現行Webの生成り色、深緑、角丸の月パネル、上部の「わたしたち」、下部の追加操作を踏襲。フォントはiOSのシステムフォントです。
- 日曜始まりの月表示、前月/翌月/今日、日付選択と予定一覧。予定をタップすると詳細編集。
- 新規予定はかんたん入力を起点に、解析結果をプレビューして保存、または詳細入力で調整。詳細入力への切り替え時も解析済みの予定名・日時を引き継ぎます。
- 「明日11–13時 ランチ」→入力時点の端末日付の翌日11:00〜13:00。今日/明日/明後日、全角数字、分指定、ハイフン・波線に対応。同日の時間範囲が対象で、日跨ぎは詳細入力で指定します。
- memory一覧の記録をタップすると、日付・写真・メモを日記のように表示。記録の追加・編集、写真の選択/入れ替え/取り外し、メモ保存。写真だけ・メモだけでも登録可能です。
- 写真はPhotosPickerで選択し、向きを補正した長辺最大1600pxのJPEGに変換してアプリ内にコピー。原本の写真ライブラリは変更しません。
- 設定に「アカウント」「招待」「端末間同期」「写真のバックアップ・復元」「外部カレンダー連携」「ウィジェット」を「対応予定」と表示。

この試作には予定の削除、繰り返し、終日、日/週表示、祝日判定、テーマ変更、Webデータ移行、課金は含みません。Webの複数人共有に基づく写真枚数制限は移植せず、記録1件に写真1枚を保存します。

## 保存と架空データ

Application Support/hour/library-v1.jsonに予定・日記の情報、photos/にJPEGを保存します。アプリ再起動時に読み直します。保存成功後に画面を更新し、失敗時は入力を残してエラーを表示。写真の入れ替えは新しい写真とJSONの保存が成功してから古い写真を除去します。

保存データが破損・未知バージョン・写真欠損の場合は、初期データで上書きせず、エラーを表示して追加/編集を停止します。アプリ削除時にはアプリ内データも消えます。独自のバックアップ/復元や同期は未実装です。OSの端末バックアップ設定は別途適用されます。

初回（保存ファイルが存在しない場合）だけ、架空の予定2件と日記2件を登録します。写真サンプルはコードで描いた架空の公園イラストです。実在する人物・ユーザーの予定・写真は使用していません。以後の起動ではサンプルを再追加しません。

## 元のWeb版とブランチ

参照元はmainのcommit 538fb7360958e036e5c2ca6e5456aedf5dc37d1e。
Web版は直下のindex.html / app.js / style.cssで、hosting.jsonはdistを配信先に指定していますが、参照時点のGitHubにdist/自体はありません。

mainから作業ブランチ codex/hour-ios-local-memory を作成。iOSの追加はios/内、クラウドMacの検証用ワークフローは.github/workflows/ios-check.ymlです。既存Web版・hosting.jsonを保持し、dist/の作成・削除・変更も行っていません。[ドラフトPR #1](https://github.com/Sorarararaararaarra19/hour/pull/1)でレビュー中です。mainへのマージ・公開はしていません。

## Windowsで実行した確認

```sh
node ios/Scripts/validate-project.mjs
git diff --check main
git diff --exit-code main -- app.js index.html style.css hosting.json
```

- OpenStep形式のproject.pbxprojを解析し、81オブジェクトの参照、18個のアプリSwiftソース、単体/UIテストの所属、Debug/Release設定、共有スキームを検査：合格。
- スキーム・workspaceのXML、アセットのJSON、アプリアイコン、サンプル画像のリソース登録、設定の6項目、Swiftの文字列/括弧の簡易検査：合格。
- 既存Webファイルの差分なしを確認。
- Swift/XcodeはWindows環境にありません。静的検査はSwiftの型検査やビルド成功の代わりにはなりません。ビルド・シミュレーター・テストの実行結果は、PRと[GitHub Actions](https://github.com/Sorarararaararaarra19/hour/actions)に記録します。

## macOSでの確認手順

リポジトリにios/を追加した状態で、以下を実行します。

```sh
# Foundationだけのロジック・保存テスト22件
cd ios
swift test
cd ..

# プロジェクトとシミュレータビルド
xcodebuild -list -project ios/Hour.xcodeproj
xcodebuild -project ios/Hour.xcodeproj -scheme Hour -configuration Debug -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build

# 使用可能なシミュレータを確認
xcodebuild -project ios/Hour.xcodeproj -scheme Hour -showdestinations
# 写真のUIテスト用の架空画像2枚に、識別できる固定の撮影日時を設定
# 元のPNG、シミュレーター標準の写真や既存の個人用写真は変更しない
swift ios/Scripts/prepare-photo-fixtures.swift /tmp/hour-picker-fixtures
xcrun simctl addmedia <SIMULATOR-UUID> /tmp/hour-picker-fixtures/garden.jpg /tmp/hour-picker-fixtures/icon.jpg
# 実際のIDを代入して、単体22件＋UI6件を実行
xcodebuild -project ios/Hour.xcodeproj -scheme Hour -destination 'platform=iOS Simulator,id=<SIMULATOR-UUID>' CODE_SIGNING_ALLOWED=NO test
```

単体テストは自然文入力、全角数字・時刻エラー、年越し・閏日・夏時間、4/5/6週の月、予定の追加/編集とID維持、保存/再読み込み、写真の保持/入れ替え/削除、保存失敗・破損・未知バージョン・欠損写真・不正なファイル名を対象にします。

UIテスト6件は、3タブ・日記詳細・設定、予定のかんたん入力→編集→再起動、かんたん入力→詳細入力への予定名・日付・開始/終了時刻の引き継ぎと保存、メモの登録→編集→再起動、写真ピッカーでの写真/メモ登録→再起動→写真の入れ替え/メモ編集→再起動、写真取り外し→メモを残して再起動を対象にします。写真の登録・入れ替えは縦横比の異なる架空画像2枚を使い、日記に表示した画像の縦横比と再起動後の一致も検査します。各段階の写真スクリーンショットをテスト結果に添付します。

DebugビルドのUIテストだけが専用のui-test-fixtureサブディレクトリを使用し、通常のデータはリセットしません。写真のUIテストは架空画像の撮影日時（公園：2001年1月2日、アイコン：2001年1月3日）でサムネイルを識別し、それぞれ1枚だけ存在することを確認します。標準の写真は残し、別の写真を無作為に選択しません。GitHub Actionsは一時的な検証用シミュレーターに撮影日時を設定したコピー2枚をインポートします。テストを同じシミュレーターで繰り返す場合は、画像を重複インポートしないでください。最新コミットの実行成否・実測件数はPRとActionsの結果を参照してください。

## iPhoneでの確認手順と残項目

1. MacのXcodeでHour.xcodeprojを開き、Hourスキームを選択。
2. Hour targetのSigning & Capabilitiesで自身のDeveloper Teamを選択。Bundle Identifierのcom.example.hour.prototypeを自身用の一意な値に変更し、自動署名を設定。Team ID・証明書・秘密情報は含めていません。
3. MacにiPhoneを接続して実行先に選び、必要に応じて端末のデベロッパモードを有効にしてRun。
4. 架空の初期予定・日記を確認し、「明日11–13時 ランチ」の追加、日付選択、予定編集を確認。
5. memoryで写真を選んでメモとともに保存。日記表示・写真の入れ替え/取り外し、写真だけ/メモだけの記録を確認。
6. アプリを強制終了して再起動し、予定の変更・メモ・写真が残ることを確認。
7. 小型iPhone、大きな文字、VoiceOver、キーボード表示時の操作、写真選択のキャンセル/読み込み失敗を確認。

Windowsからこのソースだけを直接iPhoneにインストールすることはできません。Apple Developer Program加入済みでも、ビルド・署名にはMacのXcodeまたはmacOSビルド環境が必要です。GitHub Actionsの検証は署名なしのシミュレーター用で、実機へのインストールや配信は行いません。

参考: [Apple PhotosPicker](https://developer.apple.com/documentation/photokit/bringing-photos-picker-to-your-swiftui-app)、[Apple Application Support](https://developer.apple.com/documentation/foundation/using-the-file-system-effectively)。

## ファイル構成

- HourApp.swift / ContentView.swift / HourTheme.swift：起動・3タブ・配色。
- Calendar/：月表示・予定一覧・予定入力と編集。
- Memory/：一覧・日記詳細・写真/メモ入力・画像変換。
- Settings/：対応予定の表示。
- Models/ / Storage/：データ・自然文解析・JSON/写真の保存。
- Resources/：架空のサンプル画像。
- HourTests/ / HourUITests/：単体テスト・画面操作テスト。
- Scripts/：Windowsで実行できる構造検査とプロジェクト再生成。

`node ios/Scripts/generate-project.mjs` でプロジェクト・スキーム・アセットを再生成できます。Xcodeで手動変更したプロジェクト設定は再生成時に置き換わるため、通常の起動には実行不要です。
