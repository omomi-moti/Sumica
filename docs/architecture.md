# アーキテクチャ上の決定

**なぜそうするか** を書く。何を作るかは [spec.md](spec.md)、データと関数の定義は [domain-model.md](domain-model.md)、行動ルールは [CLAUDE.md](../CLAUDE.md)。フレンド機能のサーバーは [friends.md](friends.md)。

実装しながら変わりうる。変わったらこのファイルを更新する。

---

## 1. 設計の根幹

### 汚れ度は永続化しない

`lastVerifiedCleanAt` からの純粋関数で毎回算出する。ごみの溜まり具合も同じ。

タイマーで汚れ値を加算する実装にすると、アプリ非起動中の経過補完・バックグラウンド復帰・端末時刻の変更・保存タイミングを全部自前で抱えることになる。

純粋関数にすると永続化対象は `Date` 1つで済み、テストが書け、**閾値到達時刻を逆算できる**。この逆算可能性が、サーバなしでローカル通知を成立させる根拠になる。

副産物として、**未来の任意時刻の汚れ度を今計算できる**。通知を数日分まとめて予約できるのはこの性質による。

### 現在時刻は引数で受け取る

`Engine/` 内の関数は `Date()` を呼ばない。記録を持つ Store は、時刻をすべて `AppClock` から受け取る。

上記の「逆算」も、テストも、時刻を注入できることが前提になっている。`Date()` を内部で呼ぶと、任意の経過時間に対する検証ができなくなる。テストでも `Date()` ではなく固定日時を使う。

設定の「時間を進める」も、`AppClock` が先の時刻を返すだけで成り立っている。

### 計算は描画層に置かない

汚れ・通知・ごみの日の計算は `Engine/` に置く。`Render/` は「時刻を渡すと汚れ度を返す関数」を受け取って描くだけにする。

描画の都合で計算が変わると、画面と通知で聞く場所が食い違う。

埃の配置（`DustScatter`）と掃除道具の往復の道筋（`MopRoute`）も `Engine/` にある。乱数のシードは区画ごとに固定し、描き直すたびに粒が踊らないようにする。家具をよける計算（`Render/MopPath.swift`）だけは、家具の実際の形が要るので描画層に置く。

### 区画は長方形のみ

理由と却下した選択肢は [domain-model.md](domain-model.md) に記載。要点は「頂点配列にしても凹形状は扱えないため、複雑さを払う見返りが無い」。

---

## 2. 技術選定

| 項目 | 選択 | 理由 |
|---|---|---|
| 言語 | **Swift 6**（言語モード 6） | データ競合をコンパイル時に検出する。SwiftData の `ModelContext` は `Sendable` でないため、どこが `@MainActor` に閉じているべきかが明示される |
| デプロイメントターゲット | **iOS 26.1** | §2.1 |
| Xcode | **26.1.1** | |
| UI | SwiftUI | `RealityView` が SwiftUI 側にある。UIKit から使うにはラップが要る |
| 状態管理 | `@Observable`（Observation） | §2.2 |
| 永続化（部屋の状態） | SwiftData | §2.3 |
| 永続化（設定値・ガレージ） | `UserDefaults` | §2.3 |
| 描画 | RealityKit（`RealityView`） | §3 |
| 通知 | `UserNotifications`（ローカル） | 閾値到達時刻を逆算できるため、配信判断をサーバに置く必要がない（§1） |
| テスト | Swift Testing | 対象が純粋関数なので `@Test(arguments:)` で境界値を表として渡せる。XCTest だと同じことをループで書くことになる |
| **アプリに入る依存** | **ゼロ** | 描画・永続化・通知・テストがすべて標準フレームワークで揃っており、入れる候補が存在しない |

「依存ゼロ」は**アプリバイナリに入るもの**の話。開発ツールは別枠（§6）。サーバー（`server/`、まだない）も別枠で、Hono と Drizzle を使う。選んだ理由と、比べた候補は [friends.md](friends.md) §3 にある。依存を減らすこと自体が目的ではなく、必要が生じていないだけ。

### 2.1 デプロイメントターゲット

**使う API の下限は iOS 18。**

| API | 必要バージョン |
|---|---|
| `RealityView` | **iOS 18** |
| SwiftData / Observation | iOS 17 |

RealityKit が最も高い下限を要求する。ここが実質的な足切りライン。

**では 18 に置かず 26.1 にする理由。** 下げても得るものが無い。対応端末が増えても利用者は増えず、代わりに `#available` の分岐と旧 OS での確認という作業だけが残る。

積極的な理由もある。描画の中心である RealityKit は毎年 API が増える領域で、低く張ると実装中に「使いたい API が下限を超えている」が発生し、結局その時点で上げることになる。最初から最新に置けばこの判断自体が発生しない。

### 2.2 状態管理

`@Observable` を使う理由は記述量ではなく、**再評価の粒度**にある。

| | 変更を伝える単位 |
|---|---|
| `ObservableObject` | オブジェクト全体。`objectWillChange` が1つしかないため、どのプロパティが変わっても、そのオブジェクトを見ている View がすべて再評価される |
| `@Observable` | プロパティ単位。View の `body` が実際に読んだプロパティを実行時に記録し、**それが変わった View だけ**を再評価する |

**このアプリでは差が具体的に出る。** メイン画面には、毎フレーム動く 3D の部屋と、1日に数回しか変わらない下段のカードが同居している。`ObservableObject` だと、どちらか一方が変わっただけで両方が再評価される。

副次的に `@Published` の付け忘れが構造的に起きなくなる（プロパティが素の `var` のままでよい）が、これは理由の主ではない。

### 2.3 永続化

**保存先を2つに分ける。**

| 対象 | 保存先 | 理由 |
|---|---|---|
| 部屋の状態（`RoomRecord`） | SwiftData | 将来、確認履歴が増える余地がある |
| ガレージ（`GarageRecord`） | `UserDefaults` | 種類は5つまでで増えない。まとめて書けば足りる |
| 設定値 | `UserDefaults` | 1つずつ独立した値。関連も検索も要らない |

`SettingsStore` は独立した値しか持たないので、Repository を挟まない。

**ウィジェットには写しを渡す。** 別のプログラムなので、アプリの保存先は読めない。記録が変わるたびに、要る分だけを JSON にして App Group の場所へ書く（`WidgetSnapshot`）。ウィジェットは読むだけで、書き戻さない。

- ウィジェットでは 3D を描けない（[使える部品](https://developer.apple.com/documentation/widgetkit/swiftui-views)に RealityView がない）。アプリが、先の日の分まで部屋の写真を撮っておく（`RoomStudio`）。撮る間は画面が一瞬止まるので、動きのない場面を待つ
- App Group を足すと、SwiftData は何も言わなくても保存先をそちらへ移し、前の版の部屋を見失う。`groupContainer: .none` で、アプリ専用の場所に固定する

以下は SwiftData 側の話。

保存するのは `Room` 1件と、それにぶら下がる `Area` が最大5件。検索も並べ替えもしないものは JSON にして、間取りで1つ、曜日・約束・途中の掃除・日ごとの返事で1つの値で持つ。

比較対象は2つ。

| 候補 | 判断 |
|---|---|
| **Core Data** | SwiftData と同じ永続化スタック（SwiftData は Core Data の上に構築されている）。できることはほぼ同じで、選ぶとすれば段階的なスキーマ移行を細かく制御したい場合。今回はスキーマが小さく、そこまでの制御を必要としない。`@Model` の分、SwiftData の方が記述が素直 |
| **`Codable` + ファイル** | 全体が木構造1つなので、まるごと JSON に書けば足りる。フレームワークも `@Model` も要らない最小構成。**現時点の要求だけを見ればこれで十分** |

その上で SwiftData を選ぶ理由は、**件数が伸びるデータが入る余地があること。** halfLife の自動調整（[spec.md](spec.md) §2.3）を入れる場合、確認履歴という時系列データが増え続ける。まるごとの読み書きだと、件数に比例して毎回の読み書きが重くなる。

**`@Query` は使わない。** View が保存の仕組みを直接知ると、Repository で隠した意味がなくなる。変わったことは、Store の `@Observable` で View に伝わる。

**決め手は強くない。** この規模ならどちらでも成立する。**現時点の要求に対してはオーバースペック**であることは認識した上で選んでいる。

---

## 3. 3D は RealityKit — SceneKit を使わない理由

WWDC25 の「Bring your SceneKit project to RealityKit」セッションで、SceneKit のソフト非推奨が公式に発表された。今後は重大なバグ修正のみで新機能なし、ドキュメント上も deprecated。Apple の公式見解は「新規プロジェクトでは SceneKit を避け、RealityKit を使う」。

当初 SceneKit を候補にしていた根拠は「非ARの単純表示ではカメラ制御が自前になる」だったが、これも誤り。`.realityViewCameraControls(.orbit) / .dolly / .pan` が用意されており、SwiftUI のモディファイアとして軌道カメラが使える。

**カメラは自前で動かす。** 掃除する区画へ寄る・平面図に切り替える・どの向きでも部屋を画面の中央に置く、の3つが要るため、`.realityViewCameraControls` は使わず `Render/CameraRig.swift` で位置を決める。標準のカメラには、orbit 操作中に `cameraTarget` を変更するとカメラの注視点が不正になる不具合が報告されている。

### 見た目と軽さの釣り合いをどう決めたか

見せたいのは「時間とともに汚れ、掃除すると綺麗になる部屋」。写真のような細かさより、次の3つが一目で伝わることを優先する。

1. 綺麗な所と汚れた所の違い
2. いまが朝か夜か
3. 家具がそこに置いてある感じ（足元の影と暗がり）

掃除中は曲を流したまま数分開いておくので、一瞬の速さより、続けて描いても熱くならないことを大事にする。そこで**「直す前より重くしない」を先に決め、その中で見た目の差がいちばん大きい物から入れた。** 毎フレームの重さが増える案は、上の3つのどれかがはっきり良くなるときだけ選ぶ。

| 試したもの | 見た目 | 描く重さ（GPU） | 決めたこと |
|---|---|---|---|
| 時刻ごとの環境光4枚、背景の光、台座の影 | 差がいちばん大きい。夕方と夜が別の部屋に見える | 1〜4%増（測定のぶれと同じくらい） | 入れた |
| 夜の灯りを6つから3つに | 壁の丸い跡が消える | 14%減 | 入れた |
| 球を粗く | 見分けがつかない | 下とあわせて5〜8%減 | 入れた |
| 綿ぼこりをまとめて描く（`MeshInstancesComponent`） | 見分けがつかない | やめると4〜5%増（CPU は6〜7%増） | **やめた。アプリごと落ちる**（下の決まり） |
| 太陽の影 | ないと家具が浮いて見える | 全体の約25% | 残した |
| 輪郭のぎざぎざを消す処理（MSAA） | ないと輪郭が荒れる | 切ると約3割減 | 残した |
| 画面全体への後処理（にじみ・暗がり） | 差が小さい | 23〜29%増 | 入れない |
| 壁の凹凸 | 綺麗な壁が汚れて見える | 測っていない | 入れない。1 とぶつかる |
| 描く細かさを3倍から2倍に | 少しぼける | 25〜42%減 | 端末が熱くなったときだけ下げる（`RenderDetail`） |
| 家具を1つずつの形にまとめる | すき間の暗がりも付けられる | 2〜4%減（CPU は13〜20%減） | 家具の形が固まってから決める |

綿ぼこりもまとめていたときは、直す前と比べて昼はほぼ同じ（−6〜+3%）、夜は12〜16%軽かった。いまは、汚れた部屋でそこから4〜5%重い。

数字は M4 の Mac で、直す前と後を交互に描いて比べた割合（2026年12月）。**iPhone の実機では測っていない。** 1秒60枚で描くには1枚を16.6ミリ秒より短く終える必要があり、測ったらここに書き足す。

### 重くしないための決まり

- 変わらないものは先に計算し、毎フレームは値を渡すだけにする。画面全体への後処理は入れない。試したところ、描く時間が2〜3割増えるわりに見た目の差が小さかった
- 夜に照らす光源は3つまで（`LampLight.limit`）。残りの灯りは傘だけを光らせる。点光源は、届く範囲の画素すべてに計算が増える
- 埃の粒のように数が多くて小さい物は、影を落とさない（`DynamicLightShadowComponent(castsShadow: false)`）。汚れた部屋でいちばん重かったのは、この影だった
- `MeshInstancesComponent` は使わない。同じ形をまとめて描けて軽いが、RealityKit が中のバッファを1〜4秒ごとに作り替え、端末が忙しくて描くのが遅れていると、使っている途中の古いほうを捨てて、アプリごと落ちる。置き方の書き込みをやめても、`withMutableTransforms` で書いても起きる（2026年12月、iOS 26.1 のシミュレータで確認。実機と、それより新しい iOS では確かめていない）。同じ形が並ぶ物は、形と材質を使い回して1つずつ描く（`DustGrains`）
- 球は `Kit.ball` を使う。`generateSphere` は1つで約6,700枚の三角形があり、小さな球を並べただけで部屋より重くなる。家具の仕組みを使わない猫の顔も、同じ理由で自前の軽い球を使う（`CatFace.ball`）
- 部屋とガレージの両方を描くのは、行き来の間だけにする。画面から外れたほうは、着くのを待たずにすぐ消す（`RoomStage+Garage.swift`）
- 明かりの部品も、値が変わったときだけ設定し直す。同じ値でも、設定すると描画の準備がやり直しになる
- 端末が熱くなったら（`ProcessInfo.thermalState` が `serious` 以上）、描く細かさを3分の2に下げ、冷めきったら（`nominal`）戻す。間の `fair` では変えない。境目で何度も切り替わると、ぼけたり戻ったりが目につく。下げるのは 3D だけで、文字やボタンはそのまま
- 毎フレーム変わる絵は `PixelTexture` で書き換える。材質の書き換えは重いので、値が変わったときだけにする

数の上限は `RenderWeightTests` で確かめている。部屋全体で部品600個（綿ぼこりは別に500粒）・三角形50万枚、家具1つで100個・3万5千枚、灯りは3つまで。部屋を眺めるときの数で、猫も入れて数える。猫に寄ったときに描く毛の層（約37万枚）は入れていない。見た目を足して落ちたら、上限を上げる前に、ほかを減らせないか考える。

家具は40個まで置ける（`RemodelViewModel.itemLimit`）。上限まで置いた部屋は、はじめの部屋（27個）より GPU で9〜14%、CPU で2割ほど重い（Mac での計測）。

### 光の決まり

- 太陽・環境光・灯りの3つで描く。環境光（`Sky.ambient`）を上げると影が消え、どこも同じ明るさの平らな部屋になる。暗いと感じたら、先に太陽の強さを上げる
- 環境光は朝・昼・夕・夜の4枚の絵で、近い2枚を混ぜる（`Ambience`）。時刻の位置は `Sky.phase` で、4 で一周する
- 器具の見えない天井の灯りは、近くどうしを1つにまとめて高い所から照らす。1つずつ低い所に置くと、壁に丸い跡が出る

### 家具の見た目を揃える決まり

- 色だけでなく素材も指定する（`.wood`・`.fabric`・`.ceramic`・`.metal`）。つやと模様は素材で決まるので、家具ごとに `rough:` を変えない
- 縁は必ず丸める。`kit.box` は `r:`、`Sculpt` は `edge:` や `round:`
- ひと続きの物は1つの `Sculpt` にする（浴槽・便器・一本脚の机など）。重ねた箱や球でごまかさない
- 同じ色の細かい部品（脚・桟・本など）は `Sculpt.joined` で1つにまとめる。部品の数だけ描く手間が増えるので、棒を10本並べるなら10個ではなく1つにする
- 置く広さと、物が乗る高さは `FurnitureKind.footprint` と `surface(...)` に合わせる。ずれると、埃や猫が浮く（`SculptTests` で確かめている）

### 家具の情報の持ち方

**1件1行の表にする**（`Engine/FurnitureKind.swift` の `spec`）。以前は名前・大きさ・色などを項目ごとの `switch` に分けていて、1つ足すのに9か所を直し、`default` のある項目は書き忘れても通っていた。

- 表には既定値も `default` も付けない。書き忘れた所は、コンパイルエラーで分かる
- 家具どうしの違いは大きさや色などの値なので、型は分けない。プロトコルは、既定の実装を書くと書き忘れが通り、従う型の一覧も作れない。独自の動きをする家具を入れるときに、その動きだけに使う
- 「猫が乗る」のような部屋での役割は、まとまり（`FurnitureFamily`）の表に置く。使う側は家具の名前を並べず、`family.spec.catSits` のように聞く
- 値の間違いと、保存に使う名前の変更は、コンパイルでは見つからない。`FurnitureKindTests` で確かめる

家具を足す手順:

1. `FurnitureKind` に `case` と、表の1行を足す
2. 形を作り、`Render/Furniture.swift` の `build` から呼ぶ。形違いは置き場所ごとにファイルを分けている（居室は `Furniture+Variants.swift`、棚・服・靴の収納は `+Storage`、敷物と植物は `+Floor`、水回りとキッチンは `+Water`）
3. `FurnitureKindTests` の `saved` に名前を足す
4. 下のコマンドで、一覧の絵と [furniture.md](furniture.md)（絵つきの対応表）を書き出し直す

1 と 2 を忘れるとコンパイルが、3 と 4 を忘れるとテストが通らない。形・色・表の値だけを変えたときも、4 は行う。

次の間違いは、コンパイルでもテストでも見つからないので、足したら画面で確かめる。

- 形か色を変えて、絵を書き出し忘れた
- 物が乗る面（`surface`）を書き忘れた。散らかる小物や埃が上に出ない（猫が乗るソファとベッドだけは、`SculptTests` で見つかる）
- 表の高さが、実際の形と違う。押したときの当たり判定がずれる
- 表の広さが、実際の形より大きすぎる。隣に物を置けない

絵を書き出してアプリに入れているのは、その場で描くと、一覧を開くたびに90個以上の家具を組み立てることになるため。

```bash
TEST_RUNNER_FURNITURE_ART="$PWD/Sumica/Assets.xcassets/Furniture" xcodebuild test -project Sumica.xcodeproj -scheme Sumica -destination 'platform=iOS Simulator,name=iPhone 17' -parallel-testing-enabled NO -only-testing:SumicaTests/FurnitureArtTests
```

### 猫の体の作り方

猫のコードは3つに分け、一方向にだけ使う。

| 場所 | 受け持ち | 知らないもの |
|---|---|---|
| `Render/Pet/` | 四つ足の動物の体・毛・歩き方の仕組み | 猫、部屋 |
| `Render/Cat/` | 猫の姿（`CatFigure`）と行動（`Cat`）、道のり（`CatRoute`） | 部屋、家具、掃除の進み具合 |
| `Render/RoomStage+Cat.swift` | 部屋と猫をつなぐ。部屋の値を猫に渡し、居場所と視点を決める | — |

- 部屋の一般的な型（`RoomModel` など）に、猫の名前や数字を書かない
- 部屋の側から猫へ指図しない。`tickCat` が、毎フレーム部屋の様子を見て決める。指図が2か所から出ると、行き先を取り合う
- 猫のために部屋が覚えておくことは `CatCorner` にまとめる。`RoomStage` に変数を足さない
- 家具は、位置・大きさ・乗れる高さだけの値（`CatRoute.Block`）に写してから渡す

別の動物を足すときは、`PetPlan`（骨の長さと肉づき）・姿勢・毛の柄に加えて、顔としぐさと行動も書く。使い回せるのは `Pet/` の仕組みだけ。`PetPlan` は、立った腰の高さが 0.2 ほどになる縮尺で書き、実際の大きさは `PetMotion` の `size` で決める。

1. 肉づきを、距離の式で書いた塊の重なりとして `PetPlan` に書く。そこから、継ぎ目のないひと続きの面を作る（`PetShape`）
2. 36本の骨に面をつけ、姿勢（`PetPose`）で動かす。足は着く位置で決め、ひざとひじの曲がりは計算で出す。着いた足が床を滑らないのは、このため
3. 毛は、1枚の絵ではなく、少しずつ外へずらした12枚の薄い層で生やす。遠くて毛先が見えないときは描かない

寄って見たときに猫らしく、かわいく見せるための決まり:

- 目は大きく丸く、黒目を広くする。目の色は細い輪で見せる。黒目が小さく、まわりの色が一周見えると、驚いた顔になる
- 目の光は、上に大きく1つ、反対の下に小さく1つ。上の縁だけを太くする
- 頭は丸くし、鼻・口・耳は小さくして、目より目立たせない
- 目を細めたり閉じたりしたとき、まぶたの外の端はまわりの毛の面に着ける。浮くと、目のまわりに丸い輪が見える
- 寝そべる・丸まる・起き上がる動きでは、足を踏み替えず体と一緒に動かす（`isAirborne`）。踏み替えると、ひざやひじが背中から突き出る
- 目や口の位置を動かしたら、`CatCoat` の柄の境目も合わせる。どちらも同じ座標で書いてある

重くしないための決まり:

- 体の形とシェーダは、裏で1度だけ作って使い回す（`CatFigure.mold`）。できるまで猫は出ない
- 面を曲げる計算は GPU で行う
- 着替えでは、毛の絵の中身だけを書き換える。材質を組み直すと、1匹ごとに画面が一瞬止まる
- 材質は、値を初めて入れるたびに数ミリ秒かかる。顔の部品と猫じゃらしは、値を入れ終えた1つを写して使う（`CatFace.gloss`）
- 部屋の全景では毛の層を描かない。描いても1〜3画素にしかならず、部屋全体と同じくらいの三角形がかかる
- 歩ける所の地図（`CatRoute`）は、間取りが変わるまで使い回す。道は1コマのうちに何本も探すので、部屋じゅうの升を何度も見比べない
- 猫を選ぶ一覧の絵は、並べる大きさに縮めてから持つ
- 猫じゃらしは、初めて出すときに形を作る。毛は影を落とさない

**Blender は使わない。** 外部のアプリと、画像や 3D のファイルを増やさずに済み、柄も体型も値を変えるだけで増やせるため。

### 起動画面の決まり

- `LaunchLogo` は、`LaunchHouse`・`LaunchBroom`・`LaunchSparkle` を重ねた絵と同じにする。ずれると、起動の途中で絵が動いて見える
- 絵や色を変えても前の絵が出るときは、iOS が覚えている。アプリを消す → シミュレータを再起動 → 入れ直す、の順で直る（記録も消える）

---

## 4. 層構成

**MVVM + Repository。DIコンテナは入れない。** 画面をまたいで共有する状態は Store に置く。

矢印は「左が右を使う」の向き。右から左を呼ぶことはなく、変わったことは `@Observable` かクロージャで伝わる。

```mermaid
flowchart TD
    App["SumicaApp<br/>保存先を選んで渡す"]
    Feature["Feature/<br/>View と ViewModel"]
    Shared["Shared/<br/>通知・音・振動・文言"]
    Data["Data/<br/>Store と Repository"]
    Render["Render/<br/>3D の部屋とガレージ"]
    Engine["Engine/<br/>計算と値型"]

    App --> Feature
    App --> Data
    Feature --> Shared
    Feature --> Data
    Feature --> Render
    Feature --> Engine
    Shared --> Data
    Shared --> Render
    Shared --> Engine
    Data --> Engine
    Render --> Engine
```

- 輪になる依存はない。`Data/` と `Render/` は互いを知らず、`AppViewModel` がクロージャでつなぐ
- `Shared/` が `Render/` を使うのは、3D の出来事（`StageEvent`）に合わせて音と振動を鳴らすためと、ウィジェットに渡す部屋の写真を撮るため
- `SumicaWidget/` は別のターゲット。`Engine/` と、写し・文言・色などの要るファイルだけを一緒に組み込む

| 呼び名 | 役割 | 例 |
|---|---|---|
| View | 表示だけ。押されたら ViewModel を呼ぶ。持つのは、ドラッグの始点のような指の動きの途中だけ | `RoomView`、`GarageView` |
| ViewModel | 画面1つ分の状態と操作。ほかの画面は知らない。終わったことは `onFinish` / `onClose` で伝える | `RoomViewModel`、`CleaningViewModel` |
| Store | 画面をまたいで共有する状態。変更もここを通す | `RoomStore`・`GarageStore`・`SettingsStore` |
| Repository | 記録の読み書き。どこにどう保存するかを隠す | `RoomRepository`・`GarageRepository` |
| Engine | 画面と保存を知らない計算と値型 | `Upkeep`・`NoticePlan`・`RoomLayout` |

`AppViewModel` は、これらを組み立てて、画面・タブ・シートを切り替えるだけ。

`RoomStage` は長いので、模様替え・掃除・演出・猫・ガレージをファイルに分けてある。`private` でない変数が多いのは、分けたファイルから使うため。画面の側からは触らない。

**描く物を足すときは、`RoomStage` に変数を増やさず、1つのクラスに閉じる。** 部品と「前に反映した値」はそのクラスが持ち、`RoomStage` は毎フレーム値を渡すだけにする（`Backdrop`・`Ambience`・`LampLight`・`GroundShadow`・`DustGrains`・`DustBall` がこの形）。中身を作り直しても、`RoomStage` の側は変えずに済む。

次の2つは、いまは要らないので分けていない。要るときが来たら、先に分けてから足す。

- 掃除の途中の状態（道具の位置・道のり・一筆の進み）は `RoomStage` が持っている。掃除の動きを増やすときに、1つのクラスへ出す
- 場所は部屋とガレージの2つで、`isInGarage` で分けている。3つめの場所を足すときに、場所ごとの形（位置・灯り・影・カメラ）をそろえる

### Store と Repository

```mermaid
flowchart LR
    VM["各 ViewModel"]
    NS["NotificationService"]

    subgraph Stores["Store（画面をまたぐ状態）"]
        RS["RoomStore"]
        GS["GarageStore"]
        SS["SettingsStore"]
        CK["AppClock<br/>アプリの今"]
    end

    subgraph Repositories["Repository（保存の出入口）"]
        RR(["RoomRepository<br/>protocol"])
        GR(["GarageRepository<br/>protocol"])
        SR["SwiftDataRoomRepository"]
        UR["UserDefaultsGarageRepository"]
    end

    SD[("SwiftData")]
    UD[("UserDefaults")]

    VM --> Stores
    VM --> NS
    NS --> Stores
    RS --> SS
    RS --> CK
    GS --> SS
    GS --> CK
    RS --> RR
    GS --> GR
    SR -. 準拠 .-> RR
    UR -. 準拠 .-> GR
    SR --> SD
    UR --> UD
    SS --> UD
```

- Store が知っているのは protocol だけ。テストでは、メモリの上だけの Repository と止めた時計に差し替える
- `SettingsStore` は1つずつ独立した値しか持たないので、Repository を挟まない
- 組み立てるのは `AppViewModel` の `init`。保存先だけは `SumicaApp` が選んで渡す。DI コンテナは使わない

### サーバーとの通信（まだ作っていない）

- フレンド機能の通信は `Data/` に置く。`FriendStore` が `FriendRepository`（protocol）だけを知り、`URLSession` を使うのは `RemoteFriendRepository` だけ。部屋やガレージの記録と同じ形にする
- 理由: 使うのが Store だから。`Shared/` に置くと `Data/` から `Shared/` を呼ぶことになり、依存が逆向きになる
- `FriendStore` は `RoomStore` を知らない。つなぐのは `AppViewModel`
- **`usecases` を置くのはサーバーだけ。** アプリの側では ViewModel から Store への転送になるだけで、中身がない。サーバーの側には「だれに何を許すか」「いつまで待たせるか」の判断があり、HTTP の受け口（`routes`）にも表の読み書き（`repositories`）にも属さない。1か所に置けば、HTTP も D1 も通さずに読める
- 詳しくは [friends.md](friends.md) §3・§4

### どの ViewModel が何を使うか

| ViewModel | RoomStore | GarageStore | SettingsStore | AppClock | NotificationService | RoomStage（3D） |
|---|:-:|:-:|:-:|:-:|:-:|:-:|
| Room | ○ | ○ | ○ | ○ | ○ | ○ |
| Garage | | ○ | ○ | ○ | ○ | ○ |
| Cleaning | ○ | | ○ | ○ | | ○ |
| Remodel | ○ | | ○ | | | ○ |
| Onboarding | ○ | | ○ | | ○ | ○ |
| TimeTravel | | | | ○ | | |
| CleaningDays | ○ | | ○ | | ○ | |
| PickupDays | | ○ | | | ○ | |
| Settings | | | ○ | ○ | | |
| Away | | | ○ | ○ | | |

`AppViewModel` はすべてを組み立てて、画面・タブ・シートを切り替える。`CleaningViewModel` は、曲を鳴らすために `SoundPlayer` も使う。

### 何を変えるとき、どこを触るか

| 変えたいもの | ファイル |
|---|---|
| 画面や通知の言葉 | `Shared/Copy.swift`（家具の名前だけ `Engine/FurnitureKind.swift`） |
| 小さな案（「コップを1つ片付ける」など） | `Shared/Copy.swift` の `microTasks` |
| 掃除中に綺麗になるまでの時間／道具が動く間隔 | `Engine/Tuning.swift` の `cleaningDuration`／`Engine/CleaningPace.swift` |
| 「終わった」の演出 | `Render/RoomStage+Effects.swift`、溜める長さは `RoomStage.gatherSeconds` |
| 家具が光って跳ねる「ポン」 | `Render/RoomStage+Cleaning.swift` |
| 猫の柄の種類／毛の色と模様 | `Engine/CatKind.swift`／`Render/Cat/CatCoat.swift` |
| 猫の体つき／顔／体と顔の組み合わせ | `Render/Cat/CatPlan.swift`／`Render/Cat/CatFace.swift`／`Render/Cat/CatFigure.swift` |
| 猫の姿勢／姿勢と姿勢のつなぎ・跳び方 | `Render/Cat/CatPoses.swift`／`Render/Cat/CatMoves.swift` |
| 猫が次に何をするか／獲物のねらい方 | `Render/Cat/Cat.swift`／`Render/Cat/CatHunt.swift` |
| 時刻と柄で変わる猫の過ごし方・性格 | `Engine/CatHabit.swift`。説明の文は `Shared/Copy.swift` の `catNature` |
| 猫の居場所・なでる・掃除中のじゃれ方 | `Render/RoomStage+Cat.swift`、歩く道は `Render/Cat/CatRoute.swift` |
| 猫じゃらしの形と揺れ方 | `Render/Cat/CatWand.swift` |
| 曲の時間帯とテンポ | `Engine/MusicMood.swift` |
| 曲の弾き方／和音と旋律 | `Shared/Music/Song.swift`／`Shared/Music/Harmony.swift` |
| 効果音 | `Shared/Music/CleaningSounds.swift` |
| 曲と効果音の鳴らし方（音量・左右・残響） | `Shared/Music/SoundPlayer.swift` |
| 楽器の録音 | `Shared/Music/Samples/`、読む側は `Shared/Music/Band.swift`。出どころは [music.md](music.md) |
| 色・文字の大きさ | `Render/Palette.swift` |
| 家具の種類・大きさ・最初の色・まとまり／形 | `Engine/FurnitureKind.swift` の表／`Render/Furniture.swift`、形違いは `Render/Furniture+*.swift` |
| 模様替えの家具の一覧／その絵 | `Feature/Remodel/FurnitureCatalog.swift`／`Assets.xcassets/Furniture`（書き出し方は §3） |
| どの家具がどれか | [furniture.md](furniture.md)（表から書き出したもの。手で直さない） |
| ふくらみ・くぼみ・布など、箱や球で出せない形の作り方 | `Render/Sculpt.swift` |
| 素材（木・布・陶器・金属）の手触りと模様 | `Render/Kit.swift` の `Stuff` と `Textures` |
| 家具や壁の足元の暗がり | `Render/ContactShadow.swift` |
| 時刻ごとの空の色・光の強さ | `Render/Sky.swift` |
| 環境光の絵／夜に照らす灯りの選び方 | `Render/RoomLight.swift` の `Ambience`／`LampLight` |
| 空の塗り方・星 | `Render/Backdrop.swift` |
| 台座の下の影 | `Render/GroundShadow.swift` |
| 綿ぼこりの形と描き方 | `Render/DustGrains.swift`、散らばり方は `Engine/DustScatter.swift` |
| 熱くなったときに描く細かさ | 下げる・戻すの判断は `Engine/RenderDetail.swift`、値は `Engine/Tuning.swift`、画面への反映は `Feature/App/RenderSurfaceFitter.swift` |
| 部屋を画面のどこに、どの大きさで置くか | `Render/RoomStage.swift` の `pose(for:)`、中央への寄せ方は `Render/CameraRig.swift` |
| iPad を横にしたときのカードの幅と、切り替わる大きさ | `Feature/Components.swift` の `SidePanel` |
| 間取りの見本 | `Engine/RoomLayout.swift` |
| 区画の動かし方・入れ替え | `Engine/RoomLayout+Zones.swift` |
| 汚れ方の計算／運用しながら変える値 | `Engine/Upkeep.swift`／`Engine/Tuning.swift` |
| どの場所にどの道具を使うか／道具の形 | `Engine/CleaningTool.swift`／`Render/RoomStage+Tools.swift` |
| 掃除道具の通り道 | 往復の道筋は `Engine/MopRoute.swift`、家具のよけ方は `Render/MopPath.swift`、家具の実際の形は `Render/Solid.swift` |
| 掃除の曜日の決まり | `Engine/CleaningSchedule.swift` |
| ごみの日・溜まり具合の計算 | `Engine/PickupCalendar.swift` |
| ごみの種類・いっぱいになる日数 | `Engine/TrashBin.swift` |
| 家を空ける期間・収集がない期間の数え方 | `Engine/OffPeriod.swift` |
| 掃除の途中から再開できる時間 | `Engine/CleaningSession.swift` |
| どの通知をいつ送るか | `Engine/NoticePlan.swift`、許可と予約の組み直しは `Shared/NotificationService.swift` |
| 保存する項目 | `Data/RoomRepository.swift`・`Data/GarageRepository.swift`（足し方の決まりは §5） |
| ごみの見た目／ガレージと収集車 | `Render/TrashProps.swift`／`Render/GarageModel.swift` |
| タブバー | `Feature/App/TabBar.swift` |
| アプリのアイコン | `AppIcon.icon`（Xcode から Icon Composer で開く。中身は家とほうきの SVG と背景の色） |
| 起動画面の絵と色 | `Assets.xcassets` の `LaunchLogo`（止まっている絵）と `LaunchHouse`・`LaunchBroom`・`LaunchSparkle`（動かすための部品）、`LaunchBackground` |
| 起動してから部屋に入るまでの動き | `Feature/Launch/LaunchView.swift` |

### 足さないもの

UseCase/Interactor 層（アプリでは中身が転送だけになる。サーバーには置く。上の「サーバーとの通信」）、Coordinator/Router（`AppViewModel` で足りる）、Mapper/DTO（保存する形と使う形が同じ。フレンド機能でも、サーバーの返事を `Engine/` の値型でそのまま受ける）、アーキテクチャライブラリ（依存ゼロ方針と衝突）。

---

## 5. 記録の決まり

- **項目を足すとき**は、`init(from:)` に `?? 既定値` で足す（`GarageRecord`・`TrashBin`・`RoomLayout.Item`）。Swift が自動で作る読み込みは既定値を使わないので、足さないと以前の記録を読めなくなる
- **部屋の記録に足すとき**は、Optional で足す（`SwiftDataRoomRepository` の `Plan`、`RoomRecord.Day`、`@Model` の `Area`・`Room`）。こちらには `init(from:)` がない
- **読めない記録**を、空とみなさない。Repository は投げ、アプリは「記録を開けませんでした」で止まる。空から始めると、次の保存で元の記録を消してしまう
- **知らない名前の家具**は、読めない記録とみなさない。前の版に戻したときや、家具をやめたときに起きる。描かずに `RoomLayout.unknownItems` に持ち、保存するときに書き戻すので、その家具を知っている版で開けば元に戻る
- **家具の色**は、`Palette.swatches` の番号で記録する。足すのは末尾だけにする。途中に足すと、以前の部屋の色が変わる
- **保存に失敗**したら、`onSaveFailed` で画面に伝える。Store は毎回全体を書くので、もう一度保存すれば取りこぼさない
- **汚れを数え始める時刻と、掃除した時刻は別**。`lastVerifiedCleanAt` は「片付いている」や「もう汚れている」でも動く。画面の「最後のお掃除」には `cleanedAt` を出す
- **返事には、何への返事かを残す**。ごみは収集日（`answeredFor`・`baggedFor`）、掃除は場所を記録する。押した時刻から推測すると、押し忘れや2日続く収集日でずれる
- **休んだ期間は、記録の時刻を書き換えずに計算で除く**（`OffPeriod`）。早めに終えても、期間の終わりを直すだけで済む
- **区画と間取り**は `RoomRecord` という1つの値で、一度に保存する

---

**ウインドウは1つだけ。** 記録は開いたときに読み込み、変わるたびに全体を書き直す。iPad で2つ開くと、あとから書いたほうが相手の記録を消してしまうので、`Info.plist` で1つに限る。

---

## 6. 開発環境

| 項目 | 状態 |
|---|---|
| CI | GitHub Actions（`macos-latest`）。build + test |
| Lint | **未導入。** コード量が増えてから判断する |
| リポジトリ | **public**。macOS ランナーの無料枠を気にせず CI を回せる |
| ブランチ | **ブランチを切って PR。** `main` 直コミットはしない |
| コミット規約 | Conventional Commits |

**ブランチ運用について。** 当初は「一人開発でレビュー相手がいないため `main` 直コミット」としていたが、CI がある以上 PR には「マージ前に CI が回る」という別の価値がある。

**CI で確認済みの事実:**

- シミュレータ名は Xcode 更新で消える。`iPhone 16` は Xcode 26.1 の既定セットに実体が無く、`iPhone 17` を使っている
- 起動した直後のマシンでは、シミュレータの一覧が空のことがある。`iPhone 17` が一覧に出るまで待ってから、テストを始める
- `CODE_SIGNING_ALLOWED=NO` は**不要**。シミュレータ向けビルドは "Sign to Run Locally" で通る
- `xcodebuild test` はビルドも行うため、独立した build ステップは不要

---

## 7. テスト方針

**カバレッジは追わない。計算と記録を中心に、壊れると気づきにくい所を確かめる。**

- 通知: どの通知をいつ送るか。でたらめな記録でも、過ぎた時刻や1日3通以上は予約しないこと
- 汚れ度と間取り: 途中までの掃除の効き方。区画をでたらめに動かしても、重ならず、部屋からはみ出さないこと
- 記録: 項目の足りない記録、読めない記録や保存の失敗の扱い、時間を進めて戻ったときの記録
- ごみの日: 第何週の数え方、押し忘れたときの返事の付け先
- 猫: 体の面に穴がないか、どの姿勢でも足が届くか、歩く間に足が滑らないか、性格の説明と実際の動きがそろっているか
- 描画: 家具の形が置く広さと乗る高さに合っているか、どの向きから見ても部屋が画面の中央に来るか、文字と背景の色の差
- 画面: カードの出し分け

保存先はメモリか一時ファイルなので、シミュレータの記録には触らない。テストの間は `SumicaApp` が画面を出さず、3D も本物の記録も動かさない。

**時刻は必ず引数で注入する。** 「今」は `Support.swift` の `noon` から数える。端末のタイムゾーンで作っているのは、手元が JST、CI が UTC で走るため。

UIテストは入れない。シミュレータ起動が遅く不安定で、今回の規模に対して割に合わない。`SumicaUITests` は Xcode が作ったひな形のまま残してあり、CI でも走らせない。
