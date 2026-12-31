# 家具の対応表

**手で直さない。** `Sumica/Engine/FurnitureKind.swift` の表から書き出している。直し方は [architecture.md](architecture.md) §3。

全部で93個。高さは、つかむときの当たり判定に使う値。最初の色は `Palette.swatches` の番号で、「—」は色を変えられない。

## デスク（`desk`）

| 絵 | 名前 | コードと記録での名前 | 幅 × 奥行き × 高さ（cm） | 最初の色 |
|---|---|---|---|---|
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-desk.imageset/furniture-desk.png" width="72"> | デスク | `desk` | 170 × 64 × 130 | 7 |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-writingDesk.imageset/furniture-writingDesk.png" width="72"> | 引き出しデスク | `writingDesk` | 100 × 50 × 110 | 7 |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-standingDesk.imageset/furniture-standingDesk.png" width="72"> | 昇降デスク | `standingDesk` | 120 × 60 × 128 | 8 |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-gamingDesk.imageset/furniture-gamingDesk.png" width="72"> | ゲーミングデスク | `gamingDesk` | 140 × 60 × 120 | 10 |

## 椅子（`chair`）

| 絵 | 名前 | コードと記録での名前 | 幅 × 奥行き × 高さ（cm） | 最初の色 |
|---|---|---|---|---|
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-chair.imageset/furniture-chair.png" width="72"> | 椅子 | `chair` | 50 × 50 × 100 | 0 |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-woodChair.imageset/furniture-woodChair.png" width="72"> | 木の椅子 | `woodChair` | 46 × 48 × 92 | 2 |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-gamingChair.imageset/furniture-gamingChair.png" width="72"> | ゲーミングチェア | `gamingChair` | 64 × 62 × 128 | 0 |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-stool.imageset/furniture-stool.png" width="72"> | スツール | `stool` | 36 × 36 × 46 | 7 |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-shellChair.imageset/furniture-shellChair.png" width="72"> | シェルチェア | `shellChair` | 48 × 50 × 82 | 2 |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-rockingChair.imageset/furniture-rockingChair.png" width="72"> | ロッキングチェア | `rockingChair` | 60 × 88 × 106 | 5 |

## 棚（`shelf`）

| 絵 | 名前 | コードと記録での名前 | 幅 × 奥行き × 高さ（cm） | 最初の色 |
|---|---|---|---|---|
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-bookshelf.imageset/furniture-bookshelf.png" width="72"> | 本棚 | `bookshelf` | 87 × 31 × 158 | 7 |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-cubeShelf.imageset/furniture-cubeShelf.png" width="72"> | キューブ棚 | `cubeShelf` | 114 × 32 × 98 | 6 |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-ladderShelf.imageset/furniture-ladderShelf.png" width="72"> | ラダーシェルフ | `ladderShelf` | 64 × 42 × 158 | 8 |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-steelRack.imageset/furniture-steelRack.png" width="72"> | スチールラック | `steelRack` | 90 × 36 × 176 | 3 |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-cupboard.imageset/furniture-cupboard.png" width="72"> | 食器棚 | `cupboard` | 80 × 40 × 152 | 7 |

## ソファ（`sofa`）

猫が乗る。

| 絵 | 名前 | コードと記録での名前 | 幅 × 奥行き × 高さ（cm） | 最初の色 |
|---|---|---|---|---|
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-sofa.imageset/furniture-sofa.png" width="72"> | ソファ | `sofa` | 160 × 76 × 78 | 5 |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-couchSofa.imageset/furniture-couchSofa.png" width="72"> | カウチソファ | `couchSofa` | 180 × 130 × 80 | 3 |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-armchair.imageset/furniture-armchair.png" width="72"> | 1人掛けソファ | `armchair` | 74 × 74 × 80 | 1 |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-lowSofa.imageset/furniture-lowSofa.png" width="72"> | ローソファ | `lowSofa` | 140 × 84 × 80 | 6 |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-leatherSofa.imageset/furniture-leatherSofa.png" width="72"> | 革のソファ | `leatherSofa` | 166 × 80 × 78 | 8 |

## ローテーブル（`lowTable`）

| 絵 | 名前 | コードと記録での名前 | 幅 × 奥行き × 高さ（cm） | 最初の色 |
|---|---|---|---|---|
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-lowTable.imageset/furniture-lowTable.png" width="72"> | ローテーブル | `lowTable` | 54 × 54 × 34 | 7 |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-kotatsu.imageset/furniture-kotatsu.png" width="72"> | こたつ | `kotatsu` | 116 × 116 × 50 | 0 |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-squareTable.imageset/furniture-squareTable.png" width="72"> | 棚つきテーブル | `squareTable` | 92 × 50 × 50 | 7 |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-ovalTable.imageset/furniture-ovalTable.png" width="72"> | 楕円のテーブル | `ovalTable` | 100 × 54 × 50 | 8 |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-nestTable.imageset/furniture-nestTable.png" width="72"> | 重ねテーブル | `nestTable` | 94 × 56 × 74 | 7 |

## クッション（`cushion`）

| 絵 | 名前 | コードと記録での名前 | 幅 × 奥行き × 高さ（cm） | 最初の色 |
|---|---|---|---|---|
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-beanbag.imageset/furniture-beanbag.png" width="72"> | クッションソファ | `beanbag` | 74 × 72 × 60 | 3 |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-floorCushion.imageset/furniture-floorCushion.png" width="72"> | 座布団 | `floorCushion` | 56 × 56 × 14 | 5 |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-pouf.imageset/furniture-pouf.png" width="72"> | ニットクッション | `pouf` | 50 × 50 × 34 | 4 |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-longCushion.imageset/furniture-longCushion.png" width="72"> | 長いクッション | `longCushion` | 62 × 120 × 48 | 1 |

## テレビ（`tv`）

| 絵 | 名前 | コードと記録での名前 | 幅 × 奥行き × 高さ（cm） | 最初の色 |
|---|---|---|---|---|
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-tvStand.imageset/furniture-tvStand.png" width="72"> | テレビ | `tvStand` | 120 × 36 × 100 | 7 |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-tvBoard.imageset/furniture-tvBoard.png" width="72"> | 大きなテレビ | `tvBoard` | 170 × 40 × 120 | 8 |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-wallTV.imageset/furniture-wallTV.png" width="72"> | 壁寄せテレビ | `wallTV` | 106 × 38 × 142 | 8 |

## ライト（`light`）

| 絵 | 名前 | コードと記録での名前 | 幅 × 奥行き × 高さ（cm） | 最初の色 |
|---|---|---|---|---|
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-floorLamp.imageset/furniture-floorLamp.png" width="72"> | フロアライト | `floorLamp` | 36 × 36 × 145 | 1 |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-arcLamp.imageset/furniture-arcLamp.png" width="72"> | アーチライト | `arcLamp` | 110 × 34 × 164 | 6 |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-paperLamp.imageset/furniture-paperLamp.png" width="72"> | 和紙ライト | `paperLamp` | 34 × 34 × 110 | — |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-tripodLamp.imageset/furniture-tripodLamp.png" width="72"> | 三脚ライト | `tripodLamp` | 54 × 54 × 145 | 6 |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-globeLamp.imageset/furniture-globeLamp.png" width="72"> | まるいライト | `globeLamp` | 44 × 30 × 142 | — |

## ベッド（`bed`）

猫が乗る。

| 絵 | 名前 | コードと記録での名前 | 幅 × 奥行き × 高さ（cm） | 最初の色 |
|---|---|---|---|---|
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-bed.imageset/furniture-bed.png" width="72"> | ベッド | `bed` | 206 × 75 × 82 | 3 |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-futon.imageset/furniture-futon.png" width="72"> | 布団 | `futon` | 204 × 92 × 28 | 3 |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-storageBed.imageset/furniture-storageBed.png" width="72"> | 収納ベッド | `storageBed` | 210 × 92 × 100 | 2 |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-pipeBed.imageset/furniture-pipeBed.png" width="72"> | パイプベッド | `pipeBed` | 206 × 90 × 98 | 4 |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-slatBed.imageset/furniture-slatBed.png" width="72"> | すのこベッド | `slatBed` | 208 × 92 × 80 | 5 |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-doubleBed.imageset/furniture-doubleBed.png" width="72"> | ダブルベッド | `doubleBed` | 210 × 140 × 88 | 3 |

## サイドテーブル（`sideTable`）

| 絵 | 名前 | コードと記録での名前 | 幅 × 奥行き × 高さ（cm） | 最初の色 |
|---|---|---|---|---|
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-sideTable.imageset/furniture-sideTable.png" width="72"> | サイドテーブル | `sideTable` | 40 × 40 × 70 | — |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-nightstand.imageset/furniture-nightstand.png" width="72"> | ナイトテーブル | `nightstand` | 44 × 38 × 80 | 7 |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-cTable.imageset/furniture-cTable.png" width="72"> | コの字テーブル | `cTable` | 46 × 34 × 70 | 7 |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-trayTable.imageset/furniture-trayTable.png" width="72"> | トレーテーブル | `trayTable` | 42 × 42 × 75 | 2 |

## 服の収納（`closet`）

| 絵 | 名前 | コードと記録での名前 | 幅 × 奥行き × 高さ（cm） | 最初の色 |
|---|---|---|---|---|
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-clothesRack.imageset/furniture-clothesRack.png" width="72"> | ハンガーラック | `clothesRack` | 100 × 40 × 138 | 4 |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-chest.imageset/furniture-chest.png" width="72"> | チェスト | `chest` | 80 × 42 × 120 | 7 |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-wardrobe.imageset/furniture-wardrobe.png" width="72"> | 洋服だんす | `wardrobe` | 84 × 54 × 164 | 8 |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-drawerCase.imageset/furniture-drawerCase.png" width="72"> | 引き出しケース | `drawerCase` | 78 × 42 × 98 | 4 |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-mirrorRack.imageset/furniture-mirrorRack.png" width="72"> | 鏡つきハンガー | `mirrorRack` | 72 × 46 × 162 | 1 |

## ランドリーかご（`basket`）

| 絵 | 名前 | コードと記録での名前 | 幅 × 奥行き × 高さ（cm） | 最初の色 |
|---|---|---|---|---|
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-basket.imageset/furniture-basket.png" width="72"> | ランドリーかご | `basket` | 43 × 43 × 48 | 4 |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-laundryWagon.imageset/furniture-laundryWagon.png" width="72"> | ランドリーワゴン | `laundryWagon` | 44 × 40 × 88 | 2 |

## ラグ（`rug`）

| 絵 | 名前 | コードと記録での名前 | 幅 × 奥行き × 高さ（cm） | 最初の色 |
|---|---|---|---|---|
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-rug.imageset/furniture-rug.png" width="72"> | ラグ | `rug` | 215 × 78 × 3 | 2 |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-roundRug.imageset/furniture-roundRug.png" width="72"> | 丸いラグ | `roundRug` | 150 × 150 × 3 | 5 |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-runner.imageset/furniture-runner.png" width="72"> | 細長いラグ | `runner` | 62 × 150 × 3 | 4 |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-checkRug.imageset/furniture-checkRug.png" width="72"> | 市松ラグ | `checkRug` | 160 × 120 × 3 | 10 |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-tatamiRug.imageset/furniture-tatamiRug.png" width="72"> | い草ラグ | `tatamiRug` | 172 × 172 × 3 | — |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-furRug.imageset/furniture-furRug.png" width="72"> | ムートンラグ | `furRug` | 114 × 78 × 3 | 6 |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-stripeRug.imageset/furniture-stripeRug.png" width="72"> | しましまラグ | `stripeRug` | 170 × 110 × 3 | 3 |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-flowerRug.imageset/furniture-flowerRug.png" width="72"> | お花のラグ | `flowerRug` | 130 × 130 × 3 | 4 |

## マット（`mat`）

| 絵 | 名前 | コードと記録での名前 | 幅 × 奥行き × 高さ（cm） | 最初の色 |
|---|---|---|---|---|
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-mat.imageset/furniture-mat.png" width="72"> | マット | `mat` | 68 × 46 × 3 | 1 |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-stoneMat.imageset/furniture-stoneMat.png" width="72"> | 珪藻土マット | `stoneMat` | 60 × 40 × 3 | — |

## 観葉植物（`plant`）

| 絵 | 名前 | コードと記録での名前 | 幅 × 奥行き × 高さ（cm） | 最初の色 |
|---|---|---|---|---|
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-plant.imageset/furniture-plant.png" width="72"> | 観葉植物 | `plant` | 42 × 42 × 100 | 6 |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-umbellata.imageset/furniture-umbellata.png" width="72"> | ウンベラータ | `umbellata` | 42 × 42 × 158 | 6 |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-sansevieria.imageset/furniture-sansevieria.png" width="72"> | サンスベリア | `sansevieria` | 34 × 34 × 92 | 2 |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-cactus.imageset/furniture-cactus.png" width="72"> | サボテン | `cactus` | 34 × 34 × 98 | 0 |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-monstera.imageset/furniture-monstera.png" width="72"> | モンステラ | `monstera` | 42 × 42 × 92 | 6 |

## 浴槽（`tub`）

足すと「お風呂」に置かれる。

| 絵 | 名前 | コードと記録での名前 | 幅 × 奥行き × 高さ（cm） | 最初の色 |
|---|---|---|---|---|
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-tub.imageset/furniture-tub.png" width="72"> | 浴槽 | `tub` | 80 × 142 × 66 | 6 |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-clawTub.imageset/furniture-clawTub.png" width="72"> | 猫足バスタブ | `clawTub` | 80 × 142 × 64 | 6 |

## お風呂の椅子（`bathStool`）

足すと「お風呂」に置かれる。

| 絵 | 名前 | コードと記録での名前 | 幅 × 奥行き × 高さ（cm） | 最初の色 |
|---|---|---|---|---|
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-bathStool.imageset/furniture-bathStool.png" width="72"> | お風呂の椅子 | `bathStool` | 30 × 30 × 26 | 9 |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-hinokiStool.imageset/furniture-hinokiStool.png" width="72"> | ひのきの椅子 | `hinokiStool` | 32 × 24 × 24 | — |

## 洗面器（`bucket`）

足すと「お風呂」に置かれる。

| 絵 | 名前 | コードと記録での名前 | 幅 × 奥行き × 高さ（cm） | 最初の色 |
|---|---|---|---|---|
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-bucket.imageset/furniture-bucket.png" width="72"> | 洗面器 | `bucket` | 24 × 24 × 14 | 1 |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-hinokiPail.imageset/furniture-hinokiPail.png" width="72"> | ひのきの桶 | `hinokiPail` | 26 × 24 × 18 | — |

## ボトルラック（`bathRack`）

足すと「お風呂」に置かれる。

| 絵 | 名前 | コードと記録での名前 | 幅 × 奥行き × 高さ（cm） | 最初の色 |
|---|---|---|---|---|
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-bathRack.imageset/furniture-bathRack.png" width="72"> | ボトルラック | `bathRack` | 52 × 15 × 60 | — |

## 洗濯機（`washer`）

| 絵 | 名前 | コードと記録での名前 | 幅 × 奥行き × 高さ（cm） | 最初の色 |
|---|---|---|---|---|
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-washer.imageset/furniture-washer.png" width="72"> | 洗濯機 | `washer` | 58 × 58 × 88 | 6 |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-topWasher.imageset/furniture-topWasher.png" width="72"> | 縦型洗濯機 | `topWasher` | 56 × 58 × 98 | 6 |

## トイレ（`toilet`）

足すと「トイレ」に置かれる。

| 絵 | 名前 | コードと記録での名前 | 幅 × 奥行き × 高さ（cm） | 最初の色 |
|---|---|---|---|---|
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-toilet.imageset/furniture-toilet.png" width="72"> | トイレ | `toilet` | 76 × 46 × 70 | — |

## 洗面台（`basin`）

足すと「トイレ」に置かれる。

| 絵 | 名前 | コードと記録での名前 | 幅 × 奥行き × 高さ（cm） | 最初の色 |
|---|---|---|---|---|
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-basin.imageset/furniture-basin.png" width="72"> | 洗面台 | `basin` | 66 × 40 × 78 | — |

## トイレットペーパー（`rolls`）

足すと「トイレ」に置かれる。

| 絵 | 名前 | コードと記録での名前 | 幅 × 奥行き × 高さ（cm） | 最初の色 |
|---|---|---|---|---|
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-rolls.imageset/furniture-rolls.png" width="72"> | トイレットペーパー | `rolls` | 26 × 13 × 24 | — |

## ごみ箱（`trashBin`）

| 絵 | 名前 | コードと記録での名前 | 幅 × 奥行き × 高さ（cm） | 最初の色 |
|---|---|---|---|---|
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-trashBin.imageset/furniture-trashBin.png" width="72"> | ごみ箱 | `trashBin` | 19 × 19 × 26 | 2 |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-pedalBin.imageset/furniture-pedalBin.png" width="72"> | ペダルごみ箱 | `pedalBin` | 30 × 34 × 62 | 6 |

## キッチン（`kitchen`）

足すと「キッチン」に置かれる。

| 絵 | 名前 | コードと記録での名前 | 幅 × 奥行き × 高さ（cm） | 最初の色 |
|---|---|---|---|---|
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-kitchen.imageset/furniture-kitchen.png" width="72"> | キッチン | `kitchen` | 150 × 56 × 108 | 2 |

## 冷蔵庫（`fridge`）

足すと「キッチン」に置かれる。

| 絵 | 名前 | コードと記録での名前 | 幅 × 奥行き × 高さ（cm） | 最初の色 |
|---|---|---|---|---|
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-fridge.imageset/furniture-fridge.png" width="72"> | 冷蔵庫 | `fridge` | 56 × 58 × 138 | 6 |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-bigFridge.imageset/furniture-bigFridge.png" width="72"> | 大きな冷蔵庫 | `bigFridge` | 68 × 66 × 170 | 6 |

## 玄関（`entrance`）

| 絵 | 名前 | コードと記録での名前 | 幅 × 奥行き × 高さ（cm） | 最初の色 |
|---|---|---|---|---|
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-entrance.imageset/furniture-entrance.png" width="72"> | 玄関 | `entrance` | 160 × 110 × 3 | — |

## 靴箱（`shoeCabinet`）

| 絵 | 名前 | コードと記録での名前 | 幅 × 奥行き × 高さ（cm） | 最初の色 |
|---|---|---|---|---|
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-shoeCabinet.imageset/furniture-shoeCabinet.png" width="72"> | 靴箱 | `shoeCabinet` | 90 × 35 × 108 | 7 |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-tallShoeCabinet.imageset/furniture-tallShoeCabinet.png" width="72"> | 背の高い靴箱 | `tallShoeCabinet` | 80 × 36 × 162 | 7 |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-shoeRack.imageset/furniture-shoeRack.png" width="72"> | シューズラック | `shoeRack` | 74 × 30 × 66 | 7 |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-shoeBench.imageset/furniture-shoeBench.png" width="72"> | ベンチつき靴箱 | `shoeBench` | 90 × 34 × 48 | 5 |

## 靴（`shoes`）

| 絵 | 名前 | コードと記録での名前 | 幅 × 奥行き × 高さ（cm） | 最初の色 |
|---|---|---|---|---|
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-shoes.imageset/furniture-shoes.png" width="72"> | 靴 | `shoes` | 34 × 32 × 14 | 0 |
| <img src="../Sumica/Assets.xcassets/Furniture/furniture-rainBoots.imageset/furniture-rainBoots.png" width="72"> | 長靴 | `rainBoots` | 32 × 32 × 30 | 1 |
