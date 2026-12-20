# hourのApple認証と承認後のアップロード

対象は既存の作業ブランチ、AppleアプリID `6846750624`、Bundle ID `com.sorarararaararaarra19.hour` です。Web版、アプリ本体、Xcodeプロジェクト、既存テスト設定は変更しません。

## 通常実行（アップロードしない）

`.github/workflows/ios-testflight.yml` または `ci/ios-upload/` の変更を作業ブランチにpushすると、macos-15で単体検査、Apple API認証、hourアプリ情報のGET、Xcodeとaltoolの確認を行います。JWTの有効期間は120秒で、対象アプリ情報のGETだけにscopeを限定します。アップロード、テスター招待、App Store審査提出、一般公開は行いません。

事前設定するSecretは `HOUR_ASC_PRIVATE_KEY_BASE64`。Developer権限のチームキー `.p8` をBase64にした値です。キーIDとIssuer IDは公開識別子としてスクリプトに記載します。秘密鍵・JWT・署名ファイルはログやGit、公開アーティファクトへ保存しません。

## 明示承認後に限るアップロード

1. 認証確認の成功結果と対象コミットSHAを利用者が確認し、TestFlightへのビルドアップロードを承認します。
2. リポジトリのActions **Variables** に `HOUR_TESTFLIGHT_APPROVED_SHA` を設定し、値を承認した40文字のコミットSHAと完全一致させます。認証準備だけの段階ではこの変数を設定しません。
3. そのコミットの認証ジョブを再実行します。後続アップロードジョブはSHAが一致するときだけ動作します。default branchにワークフローがない間も、既存push実行の再実行を使えるため、mainへのマージは不要です。
4. 署名付きarchiveとIPAを新たに作成し、署名・アプリID・バージョンを確認。Appleの `altool --validate-app` を通過した場合のみ `--upload-package` を実行します。
5. Apple側の処理完了とTestFlight上のビルド表示は別途確認します。内部テスターやグループの追加、外部テスト、App Store公開はこの処理に含みません。

同じSHAへの再実行も再アップロードを発生させるため、送信の成功・不明時にはAppleのビルドを確認してから再試行してください。次のコミットへ承認は引き継がれません。ビルド番号はこのワークフローの実行番号と試行番号を使います。

`hour-apple-authentication` と `hour-apple-delivery-evidence` に、秘密値を含めない結果だけ3日間保存します。IPAとarchiveは一時領域でのみ扱い、処理終了時に削除されます。

参考: [AppleのJWTとscope](https://developer.apple.com/documentation/appstoreconnectapi/generating-tokens-for-api-requests)、[Appleのaltool](https://help.apple.com/asc/appsaltool/en.lproj/static.html)。

## 2026-12-15 の更新準備

利用者の承認により、検証コミット 9e61e4c3f5875141b1d1c062d9950c1d4a5704af と同一のアプリコードを次のTestFlightビルドへ送信します。検証は単体31件・UI9件、失敗0・スキップ0。この更新はアップロード実行を開始するための文書変更のみです。mainへのマージやApp Store公開は含みません。

## 2026-12-16 memory対策版の更新準備

アプリコードは 15edaf9e1f9623e03e6463111f34d3c5dceeefc2、検証コミットは 7c818b844c57742d0ee1462bcc08f8d1d65be2a7 です。メモ入力欄と写真選択画面の表示・キャンセル処理を変更しています。保存形式は維持しています。

iOS 27.0の検証は単体3件・UI5件、失敗0・スキップ0。iOS 18.5の全体検証結果と利用者による今回の版の承認を確認してからアップロードを有効にします。このチェックポイントはApple認証の確認用であり、未承認のアップロードは行いません。実機の症状が解消したかは、TestFlight更新後の確認が必要です。

## 外観・設定・memoryの更新準備

アプリの検証コミットは `9bd0f608d5477a3716c9778bbf4d82fc95675ea4` です。次の `88045f1ce0088fd18a17141eea6877013fa5f94b` はiOS 27のCI実行先選択のみを変更しています。この記録でApple認証の事前確認を実行します。

iPhone 16 / iOS 18.5では単体36件・UI14件が成功し、失敗・スキップともに0件です。Xcode 26.3で実機向けアーカイブ、署名検証、IPA書き出しに成功しました。iOS 27の追加検証はCIのビルド工程で止まり、iPhone実機での上書き更新は未確認です。アップロードの承認は別途確認します。

## 予定入力・詳細画面の更新準備

検証コミットは `54161c129da2ea960008eced704b6d3ee5772675` です。今回の内部TestFlight配布は利用者の承認済みです。実行用のこの記録を追加し、iOSソース・Xcode設定・署名とアップロードの処理は検証コミットと同じ内容を使います。

iPhone 16（iOS 18.5）でビルドと起動に成功し、単体39件とUI15件が通過しました。iOS 27ではテスト用写真の取り込みで追加検証が止まったため、実機では既存データの保持、memory編集・写真選択、場所検索を確認します。

## 地図アプリ選択の更新準備

検証コミットは `7de08e18c38a58628aa8d22f4fad3944b49fc7ff` です。予定詳細でAppleマップとGoogle マップを選べる版の内部TestFlight配布は利用者の承認済みです。この記録を追加して配布ワークフローを起動します。

iPhone 16（iOS 18.5）で単体40件とUI15件が成功し、実機向けの署名付きビルドも成功しました。地図アプリへの遷移は実機で確認します。
