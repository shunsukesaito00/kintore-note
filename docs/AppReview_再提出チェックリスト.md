# App Review 提出前チェックリスト（1.3.0 / ビルド 7）

最終更新日: 2026-12-22（1.3.0 (7) を審査提出済み。公開は承認後）

今回提出する `らくらく筋トレ記録` では、App内課金・プレミアム機能は提供しません。IAP の関連付けはしません。

Archive: `build/Kintore-1.3.0-7.xcarchive`  
配布用 IPA: `build/P5Export-1.3.0-7/Kintore.ipa`（Apple Distribution、`get-task-allow=false`。未アップロード）  
旧 `1.3.0 (3)` `1.3.0 (5)` `1.3.0 (6)` は提出対象にしない。Connect 既存ビルドの最大値は `4`。

## 提出可否

1.3.0 (7) を Connect へアップロードし、審査提出済み（WAITING_FOR_REVIEW）。公開は承認後（AFTER_APPROVAL）。

## バイナリ

- [x] Xcode 26.3 / iOS 26.2 SDK で Archive できる
- [x] 配布用 IPA は 1.3.0 (7)、Widget 同梱、Watch なし
- [x] Connect 既存ビルドの最大は 4。提出候補は 7
- [x] Release / IPA に DEBUG サンプル文言、テスト広告 ID、`test.txt` がない
- [x] アプリ / Widget の PrivacyInfo がある
- [x] ATT 用途文言が日本語・英語である
- [x] CloudKit entitlement を外した。HealthKit と App Group は残す
- [x] 1.3.0 (7) をアップロードした
- [x] 審査提出した（WAITING_FOR_REVIEW）

## 掲載

- [x] アプリ名: らくらく筋トレ記録
- [x] サブタイトル: 最大重量をかんたん記録
- [x] キーワード案を Connect に反映
- [x] 説明文・更新内容を反映
- [x] iPhone 4枚 / iPad 4枚
- [x] サポート URL 到達確認
- [x] プライバシーポリシー URL を Pages へ差し替え（1.3.0 側）
- [x] ATT を実装し、許可をアプリ利用の条件にしていない
- [x] 審査メモを反映
- [ ] 公開（承認後）

## 実機（ユーザー操作）

Debug ビルドで、ATT 許可・拒否、広告、HealthKit、Widget、評価依頼を確認する。未実施項目は合格にしない。データ消去はしない。
