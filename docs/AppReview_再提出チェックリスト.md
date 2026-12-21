# App Review 提出前チェックリスト（1.3.0 / ビルド 7）

最終更新日: 2026-12-22（UI 修正反映後。Connect 入力・提出・公開は未実施）

今回提出する `らくらく筋トレ記録` では、App内課金・プレミアム機能は提供しません。IAP の関連付けはしません。

Archive: `build/Kintore-1.3.0-7.xcarchive`  
配布用 IPA: `build/P5Export-1.3.0-7/Kintore.ipa`（Apple Distribution、`get-task-allow=false`。未アップロード）  
旧 `1.3.0 (3)` `1.3.0 (5)` `1.3.0 (6)` は提出対象にしない。Connect 既存ビルドの最大値は `4`。

## 提出可否

ローカルの Archive / 配布用 IPA は 1.3.0 (7)。アップロード、審査提出、公開は承認待ち。実機の ATT / 広告操作の一部は未実施のため、その項目は合格にしていない。

## バイナリ

- [x] Xcode 26.3 / iOS 26.2 SDK で Archive できる
- [x] 配布用 IPA は 1.3.0 (7)、Widget 同梱、Watch なし
- [x] Connect 既存ビルドの最大は 4。提出候補は 7
- [x] Release / IPA に DEBUG サンプル文言、テスト広告 ID、`test.txt` がない
- [x] アプリ / Widget の PrivacyInfo がある
- [x] ATT 用途文言が日本語・英語である
- [x] CloudKit entitlement を外した。HealthKit と App Group は残す
- [ ] Organizer または Transporter でアップロードする（承認後）

## 掲載

- [ ] アプリ名: らくらく筋トレ記録
- [ ] サブタイトル: 最大重量をかんたん記録
- [ ] キーワード 93バイト案を Connect に貼り、残量を確認する
- [ ] 説明文・更新内容は提出事項 §0.1
- [ ] iPhone / iPad スクショ各4枚（`screens/p4/`）
- [ ] Widget / HealthKit / Watch を掲載に書かない
- [ ] サポート URL が到達し、現行の同意・ATT 説明と一致している
- [ ] プライバシーポリシー URL を到達可能な現行 URL へ差し替える
- [ ] App のプライバシー回答が AdMob Device ID（関連付け・トラッキング）と一致している
- [x] ATT を実装し、許可をアプリ利用の条件にしていない
- [ ] IAP をこのバージョンに関連付けない
- [ ] 審査メモは提出事項 §0.1

## 実機（ユーザー操作）

Debug ビルドで、ATT 許可・拒否、広告、HealthKit、Widget、評価依頼を確認する。未実施項目は合格にしない。データ消去はしない。
