# 配完日誌

軽貨物の配完数を、仕事終わりに記録するためのiPhoneアプリです。iOS 17以降で使えます。

## 使い方

1. 「設定」で固定で休む曜日と月目標を入力します。目標は項目ごとに当月と翌月を設定でき、「進捗に表示する項目」で今日画面とウィジェットの対象を切り替えます。
2. 業務終了後、「今日」で配完数を直接入力して保存します。記録する項目だけを入力できます。実績が0個の日は `0` を入力します。
3. 「履歴」で過去の入力を確認・編集できます。臨時休と振替出勤も日付ごとに変更できます。

月目標は月末締めです。進捗に選んだ項目の累計、記録した稼働日の平均、残りの稼働日数、必要な1日あたりの個数を表示します。今日の実績を保存すると、必要ペースは次の稼働日からの計算に切り替わります。

「設定」→「記録項目」で項目名と単価を追加・編集・削除できます。初期項目は宅急便（182円／個）とネコポス（50円／個）です。実績と売上は日・月ごとに項目別で表示します。単価を編集しても記録済みの明細には保存時の単価を使い、項目を削除してもその明細は履歴に残ります。

ホーム画面で「配完日誌」のウィジェットを追加すると、設定で選んだ項目の月間進捗と次の目安が見られます。タップすると今日の記録を開きます。

日付と月の切り替えは日本時間（Asia/Tokyo）です。記録は端末のApp Groupコンテナに保存し、ウィジェットも同じ記録を読みます。入力・集計は圏外でも使えます。

## ビルド

macOSでXcodeとXcodeGenを用意します。アプリのフォルダで次のコマンドを実行してください。

```sh
brew install xcodegen
xcodegen generate
open DeliveryLog.xcodeproj
```

Xcodeで `DeliveryLog` スキームとiPhoneシミュレーターを選ぶと起動できます。`bash ci/test-ios.sh` でシミュレーター向けのビルドと集計テストを実行できます。

GitHub Actionsの `iOS build and tests` では、標準のmacOSランナーでシミュレーターのテストを実行し、`DeliveryLog-iPhone-unsigned` として未署名のiPhone向けアプリを出力します。iPhoneへインストールするには、本体とウィジェットの両方に署名が必要です。

Codemagicでは `ios-simulator` と `ios-ad-hoc` の2つのワークフローを選べます。前者はシミュレーター用のアプリを作ります。後者は署名済みIPAを作ります。

### iPhone向けの署名

- Apple Developerで `dev.deliverylog.personal` と `dev.deliverylog.personal.widget` を登録し、両方に同じApp Group `group.dev.deliverylog.personal` を割り当てます。
- 同じiPhoneを含む本体・ウィジェット用のAd Hocプロファイルを作成し、対応するApple Distribution証明書とともにCodemagicのCode Signing Identitiesへ登録します。証明書の秘密鍵と `.mobileprovision` はリポジトリ外で管理します。
- `ios-ad-hoc` のビルド成果物から、登録したiPhone向けのIPAを取得できます。
