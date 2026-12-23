<p align="center">
  <img src="docs/images/app-icon.png" width="128" alt="Sumica のアイコン。黄色い地に、白い家とほうき">
</p>

<h1 align="center">Sumica</h1>

<p align="center">自分の部屋が、時間とともに汚れて、掃除すると綺麗になる iOS アプリ</p>

<p align="center">
  <a href="https://github.com/omomi-moti/Sumica/actions/workflows/ci.yml"><img src="https://github.com/omomi-moti/Sumica/actions/workflows/ci.yml/badge.svg?branch=main" alt="CI"></a>
</p>

## 概要

Sumica（住処）は、掃除が続かない人のためのアプリです。

掃除のアプリの多くは、やることの一覧と汚れのゲージで部屋を表します。続けられていない人にとって、開くたびに終わっていない作業が並ぶ画面は、責められているように感じられます。

Sumica は、部屋を**1枚の絵**として描きます。時間がたつと少しずつ汚れ、掃除すると綺麗になります。目に入るのは「作業の一覧」ではなく「自分の部屋」です。

> [!NOTE]
> 開発中です。いま `main` にあるのは、部屋の型・間取りの座標・調整値までで、画面はまだありません。

## どんなアプリか

| | |
|---|---|
| 部屋を見る | 机まわり・床・ベッドまわり・風呂・トイレが、最後に綺麗だった時刻からの経過に応じて汚れていく |
| 1日1か所だけ答える | 「片付いていますか？」と、いちばん汚れていそうな場所だけを聞く。綺麗なら、その日は何もしなくてよい |
| 掃除する | 散らかっていたら「コップを1つ片付ける」のような小さな作業を1つ出す。モップで磨くように綺麗になる |
| 朝に知らせる | 1日1通まで。サーバーは使わず、端末の中で予約する |

### 大事にしていること

- **責めない。** 連続日数や、さぼった日数は見せない。汚れの見た目も6割で止める
- **始めるまでを短くする。** 初めて開いてから20秒以内に使い始められる
- **先に「今どう？」と聞く。** 作業を出すのは、散らかっていると答えたときだけ

くわしくは [docs/spec.md](docs/spec.md) にあります。

## ビルド方法

### 必要なもの

- Xcode 26.1.1 以上
- iOS 26.1 以上のシミュレータか実機

外部ライブラリは使っていないので、クローンすればそのままビルドできます。

### Xcode で動かす

```bash
git clone https://github.com/omomi-moti/Sumica.git
cd Sumica
open Sumica.xcodeproj
```

Scheme に `Sumica`、実行先に iPhone のシミュレータを選び、`⌘R` で起動します。

実機で動かすときは、Target `Sumica` の Signing & Capabilities で自分の Team を選びます。Bundle Identifier が使えないと出たら、自分のものに変えてください。

### コマンドで動かす

```bash
# ビルド
xcodebuild build -project Sumica.xcodeproj -scheme Sumica -destination 'platform=iOS Simulator,name=iPhone 17'

# 単体テスト
xcodebuild test -project Sumica.xcodeproj -scheme Sumica -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:SumicaTests
```

`iPhone 17` が見つからないときは、`xcrun simctl list devices available` で出てきた名前に置き換えます。

PR を出すと、同じ単体テストが GitHub Actions で走ります。

## 技術

| | |
|---|---|
| 言語 | Swift 6 |
| 画面 | SwiftUI |
| 描画 | 2D は `Canvas`、3D は RealityKit（2D のあとに作る） |
| 保存 | SwiftData、設定は `UserDefaults` |
| 通知 | `UserNotifications`（端末の中だけ） |
| テスト | Swift Testing |
| 外部ライブラリ | なし |

汚れ具合は保存せず、「最後に綺麗だった時刻」から毎回計算します。先の日の汚れ具合も計算できるので、サーバーがなくても通知を予約できます。

## フォルダ構成

これから作るものも含みます。

| フォルダ | 役割 |
|---|---|
| `Sumica/Domain/` | 汚れ具合や問いの計算。画面・保存・現在時刻に依存しない |
| `Sumica/Data/` | 保存と読み出し |
| `Sumica/Feature/` | 画面 |
| `Sumica/Render/` | 部屋の描画 |
| `Sumica/Shared/` | 通知など |
| `SumicaTests/` | 単体テスト |

## ドキュメント

- [仕様](docs/spec.md)：何を作るか
- [ドメインモデル](docs/domain-model.md)：データと計算の定義
- [アーキテクチャ](docs/architecture.md)：なぜその作りにしたか
- [ロードマップ](docs/roadmap.md)：進め方と、まだ決めていないこと
