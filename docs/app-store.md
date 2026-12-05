# App Store 提出の準備

> 名前・説明・キーワードなどの正本は `docs/app-store.json`（`.github/workflows/asc.yml` の metadata が App Store Connect に API で入れる）。ここは審査の危険と、本人がすることの記録。

| 項目 | 内容 |
|---|---|
| Bundle ID | com.enludus.daily.028 |
| アプリ名 | よふけの返本：図書館の台車パズル / After Hours: Library Carts |
| サポート URL | https://github.com/enludus-daily/app-20261205-book-carts/issues |
| プライバシーポリシー URL | https://github.com/enludus-daily/app-20261205-book-carts/blob/main/PRIVACY.md |
| 年齢区分の答え | すべて「なし」の想定（暴力・ギャンブル・Web 閲覧・生成 AI・ユーザー間の交流なし）。4+ |
| 輸出コンプライアンス | `ITSAppUsesNonExemptEncryption = NO`（標準の暗号だけ。ビルドの答えは asc が NO で入れる） |

## 審査の危険

- 4.3(b) の種類に当たらない理由：懐中電灯・効果音・占いなどではなく、決まりと 100 部屋（すべて解けて最短手数つき）を持つパズルゲーム
- 既存のアプリとの意味のある違い：箱押し（倉庫番の型）に「2 色積んだ台車は止まるまで滑る・棚の前で 1 色下ろすと軽くなる」を足し、戻す順番で動き方が変わる。先行（Sokoban/Push Box・Classical Sokoban+・Shelf Organizer）にない
- 名前：「倉庫番」は他社の商標のため、アプリ名・説明に入れない（キーワードの「倉庫番」「sokoban」は遊びの型の一般名として検索に使う。気になるなら本人が外す）
- 長く使える価値（4.2）：毎夜 3 部屋（日付の種）・続けた夜・本館の 40 の灯り・Pro の 3 館 60 部屋
- 他社の名前・絵・見た目を使っていないか：使っていない（絵はすべて Canvas の自作）
- Apple Intelligence：使わない

## 収益の道筋（本人が選ぶ）

- 買い切りの Pro ¥480（`com.enludus.daily.028.pro`、StoreKit 2）。広告なし
- 理由と勝算の表：README の「課金」

## App プライバシーの答え（下書き。申告は本人。公開 API がない）

- データの収集：**なし**（根拠：通信しない、解析・広告 SDK なし、保存は端末の UserDefaults だけ）
- トラッキング：なし
- Privacy manifest：`App/Resources/PrivacyInfo.xcprivacy`（UserDefaults: CA92.1）

## スクリーンショット

CI の artifact `screenshots`（iPhone Duo のシミュレータ）。足りない画面は本人と相談。

## 本人がすること

- [ ] 枠 028 の App を App Store Connect に足す（足したら products → TestFlight → metadata を出す）
- [ ] App プライバシーを申告する（API がない）
- [ ] 年齢区分を答える
- [ ] TestFlight で動作を確かめる（内部テストのグループ `daily-internal` に自動で配信される）
- [ ] スクリーンショットを確かめる
- [ ] 審査に提出する
