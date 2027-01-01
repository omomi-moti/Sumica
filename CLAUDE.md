# Sumica

部屋を 3D で描き、時間経過で汚れていく様子を可視化する iOS アプリ。
個人開発・短期プロジェクト。過剰な抽象化や将来拡張の先取りはしない。

## 前提環境

- Swift 6.2（言語モード 6）/ iOS 26.1 以上 / Xcode 26.1.1
- テスト: `SumicaTests` に Swift Testing（`@Test` / `#expect`）で書く。UI テストは書かない（`SumicaUITests` は Xcode のひな形のまま）
- 永続化: 部屋は SwiftData、ガレージと設定は `UserDefaults`。`@Model` は `Data/Models/` に置く

## コマンド

```bash
# ビルド
xcodebuild build -project Sumica.xcodeproj -scheme Sumica -destination 'platform=iOS Simulator,name=iPhone 17'

# テスト
xcodebuild test -project Sumica.xcodeproj -scheme Sumica -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:SumicaTests

# 単一テスト
xcodebuild test -project Sumica.xcodeproj -scheme Sumica -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:SumicaTests/<Suite>/<test>
```

`xcodebuild` の出力は数千行になる。全文を読み返さず `grep -E 'error:|warning:|Test Case.*failed'` で抽出する。

`name=iPhone 17` が見つからない場合は `xcrun simctl list devices available` で実在するシミュレータに置き換える（destination の形式は変えない）。

サーバーは `server/` で実行する（Node.js 26）。

```bash
# 最初と、package-lock.json が変わったとき
npm ci

# 型の検査
npm run typecheck

# テスト
npm test

# 手元で動かす（http://localhost:8787/health）
npm run dev

# 試験用に公開する。--env dev のない wrangler deploy は本番に出るので、使わない
npm run deploy:dev
```

push 前にテストが通ること。GitHub Actions で同じテストが走る（サーバーのテストは `server/` を変えたときだけ）。

## ディレクトリ構成

- `Engine/` 計算と値型。SwiftUI / SwiftData / RealityKit に非依存
- `Data/` 画面をまたぐ状態（Store）、保存の出入口（Repository）、SwiftData モデル
- `Render/` 3D の部屋とガレージ（RealityKit）
- `Feature/` 画面ごとに View と ViewModel を1組ずつ（`Room/` など）
- `Shared/` 通知・音・振動・文言
- `SumicaWidget/` ホーム画面のウィジェット（別のターゲット。アプリが書いた写しを読むだけ）
- `server/` フレンド機能のサーバー（Cloudflare Workers。いまは `/health` だけ）。層は `routes` → `usecases` → `repositories` / `notifiers` の一方向（[docs/friends.md](docs/friends.md) §3）

依存は `Feature` → `Shared` → `Data` / `Render` → `Engine` の一方向。間の層を飛ばして使うのはよいが、逆向きには使わない。`Data/` と `Render/` は互いを知らない。
`Data/` は永続化とその入出力、サーバーとの通信。`Shared/` はそれ以外の副作用。迷ったら聞く。

配置のルール:

- **IMPORTANT: `Engine/` 内の関数は `Date()` を呼ばない。現在時刻は必ず引数で受け取る。** 記録に使う時刻は `AppClock` から受け取る。テストでも `Date()` ではなく固定日時（`SumicaTests/Support.swift` の `noon`）を使う。
- テストはタイムゾーンに依存させない。手元は JST、CI は UTC で走る。
- 汚れ・通知・ごみの日の計算は `Engine/` に置く。View・ViewModel・描画層に書かない。
- 画面と通知の文言は `Shared/Copy.swift` に集める。サーバーが作る通知の文だけは `server/src/copy.ts` に置く。
- 運用しながら変える値は `Engine/Tuning.swift` に置く。
- 区画は**長方形のみ**。1部屋あたり最大6区画。最小タップ領域は 44pt 四方以上。
- 保存する項目を足すときは、`init(from:)` に `?? 既定値` で足す。`init(from:)` のない部屋の記録には Optional で足す。守らないと以前の記録を読めなくなる（[docs/architecture.md](docs/architecture.md) §5）。
- サーバーでも、現在時刻は `routes` で1度だけ読み、`usecases` と `repositories` には引数で渡す。

## ドキュメント

- [docs/spec.md](docs/spec.md) — 何を作るか（背景・方針・画面・通知）
- [docs/domain-model.md](docs/domain-model.md) — データと計算の定義。実装と同期が要る
- [docs/architecture.md](docs/architecture.md) — なぜそうするか（技術選定・層構成・テスト方針）
- [docs/friends.md](docs/friends.md) — フレンド機能の設計（まだ作っていない）。サーバーと通信はここを先に読む
- [docs/music.md](docs/music.md) — 楽器の録音の出どころとライセンス、曲の作り方
- [docs/roadmap.md](docs/roadmap.md) — 進め方と未決事項。最も早く古くなる
- [docs/hypotheses.md](docs/hypotheses.md)・[docs/retention-research.md](docs/retention-research.md) — 何を根拠に入れたか、何を見送ったか

仕様に関わる変更をしたら、対応するファイルも更新する。

## 制約

iOS アプリに依存ライブラリを追加しない（開発ツールを除く）。サーバー（`server/`）で使うのは Hono と Drizzle だけ（開発ツールを除く）。ほかに必要だと判断した場合は追加せず提案する。
鍵・トークン・Apple のチーム ID は、リポジトリにも Issue にも書かない。サーバーの鍵は Cloudflare の secret に入れる。

## Git

- Conventional Commits に従う（`feat:` `fix:` `refactor:` `test:` `docs:` `chore:` `ci:`）
- コミットメッセージ・PR 本文・コード内コメント・チャットの応答は日本語。識別子は英語
- ブランチを切って PR を作る。`main` に直接コミットしない
- ブランチ名は prefix + kebab-case（例: `feat/cleaning-engine`）
- git 操作（commit / push / branch / merge）と PR 操作は本人が行う。アシスタントは実行せずコマンドを提示する

## 迷ったとき

- 仕様が決まっていない点は推測で実装せず質問する。
- このファイルのルール同士が衝突したら、勝手に解釈せず衝突を指摘する。
