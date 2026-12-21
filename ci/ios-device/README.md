# hourのiPhone実機用ビルド準備

既存のシミュレーターテストとは別に、Xcode 26以上でReleaseの実機向けarchiveを作成します。アプリ本体、Xcodeプロジェクト、iOS 17.0の最低対応バージョンは維持します。

このワークフローにはApp Store Connectへのアップロード処理を含めていません。Appleアカウントへのログイン、自動プロビジョニング、TestFlight配布も行いません。

## 最初の確認

`.github/workflows/ios-device-build.yml` を作業ブランチにpushすると、インストール済みの安定版Xcode 26以上とiPhoneOS SDKを選び、署名なしの実機向けarchiveを作成します。シミュレーター用バイナリとは異なりますが、署名がないためiPhoneにはインストールできません。

検証用に提案するBundle IDは `com.sorarararaararaarra19.hour` です。ビルド時だけ上書きし、プロジェクト内の仮IDは変更しません。AppleでこのIDを登録できることは、アカウントにログイン後に確認します。

`hour-device-preflight` アーティファクトに環境・archiveログ・集計JSONを3日間保存します。archive本体や秘密鍵は保存しません。署名用のプロファイル検査8件も実行します。

## Windowsで署名の準備

WindowsのPowerShell 7.2以上で `windows-signing.ps1` を使います。MacやOpenSSLのインストールは不要です。秘密ファイルの保存先は、Gitリポジトリの外の専用ディレクトリを明示してください。

```powershell
# 例: $privateSigningPathには、作業リポジトリの外の専用フォルダを指定
pwsh -File ci/ios-device/windows-signing.ps1 -Action CreateRequest -PrivateDirectory $privateSigningPath
```

生成される `hour-distribution.certSigningRequest` はAppleへ提出する公開CSRです。秘密鍵はWindowsのDPAPIで、現在のWindowsユーザー用に暗号化して保存します。CSR・秘密鍵が存在する場合は再生成しません。同じWindowsアカウントと保存先を、証明書の取り込み時にも使います。

1. [Apple DeveloperのCertificates](https://developer.apple.com/account/resources/certificates/list)にログイン。本人認証・契約の同意が必要なら本人が操作します。
2. Apple Distribution証明書を新規作成し、公開CSRをアップロードして `.cer` をダウンロードします。既存の証明書は失効させません。上限に達していれば既存の証明書・秘密鍵の再利用を検討します。
3. [Identifiers](https://developer.apple.com/account/resources/identifiers/list)で、hourの明示的なApp IDを登録します。提案するBundle IDは上記の値です。現段階で追加のCapabilitiesは不要です。
4. [Profiles](https://developer.apple.com/account/resources/profiles/list)で、このApp IDとApple Distribution証明書を使った **App Store Connect** 配布用プロファイルを作成し、ダウンロードします。Development、Ad Hoc、Enterpriseは使いません。
5. [App Store ConnectのApps](https://appstoreconnect.apple.com/apps)でアプリを新規登録します。iOS、日本語、上記Bundle ID、SKUの例 `hour-ios-prototype` を指定。表示名hourの使用可否はApple側で確認します。アプリ登録だけではApp Storeに公開されません。
6. 証明書を秘密鍵と照合し、パスワード付きP12へ変換します。

```powershell
pwsh -File ci/ios-device/windows-signing.ps1 -Action ImportCertificate -PrivateDirectory $privateSigningPath -CertificatePath '<ダウンロードした証明書.cer>'
```

秘密鍵・P12・パスワード・プロファイルをGitに追加したり、チャットへ貼り付けたりしないでください。DPAPIのファイルは別のWindowsユーザーや別PCでそのまま復号できません。手元の保存先を消さず、バックアップや移行は別途管理してください。

## GitHubの設定

リポジトリのSettings → Secrets and variables → Actionsで設定します。接続ツールから秘密値は参照しません。

Variables:

| 名前 | 内容 |
|---|---|
| `HOUR_TEAM_ID` | Apple Developer Membershipに表示される10文字のTeam ID |
| `HOUR_BUNDLE_ID` | Appleで登録したhourの明示的なBundle ID |
| `HOUR_DEVICE_SIGNING_ENABLED` | 署名用の3つのSecretsを登録し終わったら `true` |

Secrets:

| 名前 | 内容 |
|---|---|
| `HOUR_CERTIFICATE_P12_BASE64` | P12のBase64 |
| `HOUR_P12_PASSWORD` | P12のパスワード |
| `HOUR_APPSTORE_PROFILE_BASE64` | App Store Connect用.mobileprovisionのBase64 |
| `HOUR_WIDGET_APPSTORE_PROFILE_BASE64` | HourWidgetsのApp Store Connect用.mobileprovisionのBase64 |

ウィジェットの署名には、既存のアプリIDと拡張のアプリID `com.sorarararaararaarra19.hour.widgets` の両方に、App Group `group.com.sorarararaararaarra19.hour` を割り当てます。アプリ側のプロファイルを再発行し、拡張側のプロファイルを新規作成します。両方に現在のApple Distribution証明書を含め、上の対応するGitHub Secretsを更新してください。同じアプリIDを引き続き使うため、hourの新しいApp Store Connectアプリ登録は不要です。

秘密値を画面やチャットに出さずにコピーするため、次のように実行してGitHubのSecret入力欄へ直接貼り付けます。SecretNameを表の各名前に変えて繰り返します。プロファイルの場合だけProfilePathも指定します。

```powershell
pwsh -File ci/ios-device/windows-signing.ps1 -Action CopySecret -PrivateDirectory $privateSigningPath -SecretName HOUR_CERTIFICATE_P12_BASE64
pwsh -File ci/ios-device/windows-signing.ps1 -Action CopySecret -PrivateDirectory $privateSigningPath -SecretName HOUR_P12_PASSWORD
pwsh -File ci/ios-device/windows-signing.ps1 -Action CopySecret -PrivateDirectory $privateSigningPath -SecretName HOUR_APPSTORE_PROFILE_BASE64 -ProfilePath '<配布用.mobileprovision>'
```

設定後、対象ブランチのこのワークフローまたはci/ios-device内のファイルを更新して再実行します。default branchにこのワークフローがない間は、Actionsの手動実行ボタンに依存せずブランチへのpushを使います。mainへのマージは不要です。

署名ジョブでは、プロファイルのTeam ID、Bundle ID、有効期限、用途、証明書の一致を検査し、一時キーチェーンを使ってarchive、署名検証、IPAのexportまで行います。exportの宛先はローカルで、アップロードしません。GitHubの公開アーティファクトには署名付きIPA・archive・証明書・秘密鍵・プロファイルを含めません。ログと集計のみ保存します。

## アップロード前に残ること

Appleの証明書・プロファイルを使う署名とIPA exportは、これらの登録後に実行して確認します。現在の準備コードがあるだけでは署名の成功を意味しません。

App Store Connect APIキーは今回不要です。TestFlightへのアップロードに進む場合は、実際の署名結果を確認して承認を得た後、アップロード用の認証と処理を追加します。現在のワークフローにはアップロードする手段を入れていません。

参考: [AppleのSDK要件](https://developer.apple.com/support/upcoming-requirements/requirement-20260428a)、[GitHubの署名設定](https://docs.github.com/en/actions/how-tos/deploy/deploy-to-third-party-platforms/sign-xcode-applications)、[App Store Connect用プロファイル](https://developer.apple.com/help/account/provisioning-profiles/create-an-app-store-provisioning-profile)、[アプリ登録](https://developer.apple.com/help/app-store-connect/create-an-app-record/add-a-new-app/)。
