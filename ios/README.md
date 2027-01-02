# hour iOS

SwiftUIのiPhoneアプリです。開くプロジェクトは **ios/Hour.xcodeproj**、スキームは **Hour**、最低対応はiOS 17です。

作業ブランチ: `codex/hour-ios-local-memory`。変更と実行結果は[ドラフトPR #1](https://github.com/Sorarararaararaarra19/hour/pull/1)にまとめています。既存Web版とdist/を維持し、mainへのマージとApp Store公開は行っていません。

## 現在の画面と機能

- Wish・Calendar・memoryの3タブ。設定は各画面の歯車から開き、追加は右下の「＋」を使います。
- Wish: 行きたい場所・リンク・メモ・写真・タグを保存し、内容を予定へ引き継げます。
- Calendar: 月・週・日表示、年月指定・年間一覧、月曜／日曜始まり、複数日予定の帯、終日・繰り返し・この回だけの編集、タグ・場所・メモ・リンク・共有設定の端末内保存。
- 予定入力は1画面です。自然文のかんたん入力を主画面としては使用しません。日付は「1月6日（水）」、時刻は「09:00–10:00」に統一し、年越しの範囲には両年を表示します。
- 記念日・誕生日は設定で分類し、毎月／年ごとの表示を保存。カレンダーではタイトル直前の線画風船をテーマ色で表示します。日数は開始日を1日目とし、1,000日以上を桁区切りします。
- memory: 写真・メモの登録と編集、日記／一覧、日付で絞り込み、写真の拡大、端末内バックアップと復元。
- 場所は施設・住所検索と現在地付近の検索、Appleマップ／Google マップの選択に対応します。
- 外観: 標準・丸ゴシック・明朝、文字サイズ4段階とライブプレビュー、共通16色パレット、ライト／ダーク、4色のカレンダーアイコン。
- ウィジェット6種類。今日の予定、予定と記念日、次の予定、記念日カウントダウン、memoryの写真、memoryの写真とメモ。

## 次の一括改善（未配布）

予定の詳細から「思い出を残す」でタイトル・日付・場所を引き継ぎます。記録があれば「思い出を見る」に切り替わり、memoryから元の予定やWishをたどれます。元の予定を変更・削除しても記録のスナップショットは維持します。旧v1データは任意項目なしのまま読み取れます。

「カレンダーに書き出す」はiPhone標準の編集画面に今回の1件を渡し、利用者が保存先を選んで確定します。端末に設定したGoogleカレンダー等が利用できるかは端末側の構成によります。自動同期・読み込み・重複検出ではありません。

端末内通知は設定画面で一括管理します。初期オフ、開始時刻／10分／30分／60分前、終日は当日9:00。明示的にiPhoneの許可を求める操作を用意し、許可前には予約しません。直近90日・最大60件を予定変更・起動・前面復帰時に更新します。記念日／誕生日通知と長期間アプリを開かない場合の継続補充は未対応です。UIテストの架空予定ではシステム通知を予約しません。

アカウント・招待・端末間同期・外部カレンダーの双方向同期・実際の相手への共有は準備中です。基本は端末内保存で、iCloudは利用者が有効にした場合だけ利用する設計です。現時点でiCloudを有効化・アップロードしていません。課金・公開はこの試作の対象外です。並行する工程と完了条件は[DELIVERY-ROADMAP.md](DELIVERY-ROADMAP.md)、公開準備は[APP-STORE-DRAFT.md](release/APP-STORE-DRAFT.md)を参照してください。

## 初回起動と保存データ

iCloud基盤の追加ソースと残作業は[ICLOUD-SETUP.md](ICLOUD-SETUP.md)を参照してください。Apple側の権限・コンテナ・配布用プロファイルは準備済みです。署名検証・スキーマ・実際の共有確認が残るため `HourCloudReady=false` を維持し、現在は有効化・転送できません。コードのビルドや単体検証と、実際の2アカウント共有の成功は分けて記録します。

通常の初回起動は空の状態です。架空の予定・日記・写真を自動保存しません。各タブの空の画面に追加方法を表示します。空のWishでは絞り込みと重複した追加操作を表示しません。

既存の予定・Wish・メモ・写真や、以前のバージョンで保存されたサンプルは自動削除しません。空の保存済みライブラリにもサンプルを追加しません。保存先はApplication Support/hour/library-v1.jsonとphotos/のままで、形式はversion 1を維持します。破損・未知バージョン・写真欠損の場合は、上書きで初期化せずエラーを表示します。

写真選択は原本を変更せず、向きを補正した長辺最大1600pxのJPEGをアプリ内へコピーします。写真差し替え・削除はJSONの保存成功後に古い写真を除去します。バックアップは利用者が書き出す端末内データのファイルです。端末間同期や自動の写真バックアップとは別です。

架空データはDebugの隔離されたUIテストと設定・ウィジェットのプレビューで使います。UIテストは通常データとは別のui-test-fixtureフォルダと設定領域を使い、通常データをリセットしません。初回起動のテストはHOUR_EMPTY_START=1で空から始めます。他の既存UIテストは明示された架空データを使います。

## 検証

```sh
node ios/Scripts/validate-project.mjs
git diff --check
cd ios
swift test
cd ..
xcodebuild -list -project ios/Hour.xcodeproj
xcodebuild -project ios/Hour.xcodeproj -scheme Hour -showdestinations
xcodebuild -project ios/Hour.xcodeproj -scheme Hour -configuration Debug -destination 'platform=iOS Simulator,id=<SIMULATOR-UUID>' CODE_SIGNING_ALLOWED=NO build
```

写真選択を含むUIテストでは、検証用シミュレーターに架空画像を1回だけ取り込みます。既存の写真を削除したり、シミュレーターを初期化したりする必要はありません。

```sh
swift ios/Scripts/prepare-photo-fixtures.swift /tmp/hour-picker-fixtures
xcrun simctl addmedia <SIMULATOR-UUID> /tmp/hour-picker-fixtures/garden.jpg /tmp/hour-picker-fixtures/icon.jpg
xcodebuild -project ios/Hour.xcodeproj -scheme Hour -destination 'platform=iOS Simulator,id=<SIMULATOR-UUID>' CODE_SIGNING_ALLOWED=NO test
```

公園は2001年1月2日、アイコンは2001年1月3日のEXIF撮影日時で識別します。重複取り込みは行わず、個人の写真をテスト対象に選びません。通常のアプリ修正は全体のios-check.ymlで検証し、重複する個別UI検証は必要な場合だけ手動実行します。iOS 27補助検証と署名アーカイブは別の結果として扱います。

直前の表記統一コミット1a319aaでは、Xcode 16.4 / iPhone 16 / iOS 18.5で単体68件＋UI21件の計89件成功・失敗0・スキップ0でした。今回の初回起動・空表示の変更に対する件数と結果は、完了した[GitHub Actions](https://github.com/Sorarararaararaarra19/hour/actions)とPRを参照してください。宣言されたテスト件数・構造検査は、実行成功の代わりにはなりません。

## 実機と配布

WindowsからはGitHubのmacOS環境で検証・署名ビルドを行っています。既存の内部TestFlightグループへの配布のみを使い、通常の検証ワークフローはAppleへアップロードしません。配布には承認対象コミットと既存の専用ワークフローを使います。秘密鍵・署名ファイルをソースへ含めません。

iPhoneではアプリを削除せず更新し、旧データ保持、フォント・最大文字サイズ、memoryの古いメモ編集・写真選択、場所の許可・拒否、地図とウィジェットの遷移を確認します。iOS 27の自動検証は写真取り込み工程で未完了の実行があるため、実機の確認と区別します。

## 構成

- HourApp.swift / ContentView.swift / HourTheme.swift: 起動、共通表示、3タブ、配色。
- Calendar/ / Wish/ / Memory/ / Settings/: 各画面と入力。
- Models/ / Storage/: 表示ロジック、データ、JSON・写真・バックアップ保存。
- HourTests/ / HourUITests/: 単体・画面操作テスト。
- Scripts/: プロジェクト構造検査、アイコン・テスト画像の生成。

通常の起動・修正にgenerate-project.mjsの再実行は不要です。手動調整済みのXcode設定を置き換えるため、プロジェクト再生成を通常手順には含めません。[WEB-PORT.md](WEB-PORT.md)は初期移植時点の履歴で、現行機能の一覧ではありません。
