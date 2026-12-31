import Foundation
import Metal
import Observation
import RealityKit
import SwiftUI
import UIKit
import simd

/// 毎フレーム変わる値のうち、SwiftUI 側が見るものだけを置く
@Observable
final class StageHUD {
    var sky = Sky.at(hour: 9)
    /// 拭けた割合。0〜1
    var wipeProgress: Float = 0
    /// 平面図の区画名ラベルと、問いのピンの位置
    var anchors: [AreaKind: CGPoint] = [:]
    /// 猫の居場所の、画面上の位置。姿がないときは nil。走り回る間も、読み上げの要素は居場所に置いたままにする
    var catAnchor: CGPoint?
    /// ガレージの置き場の名札の位置
    var bins: [TrashKind: CGPoint] = [:]
    /// 平面図での部屋の範囲
    var planRect: CGRect = .zero
    /// 視点が落ち着くたびに増える。画面上の位置を読み直す合図
    var restCount = 0
}

/// 音と触覚で返す出来事
enum StageEvent {
    case tick, land, begin, wipe
    /// 家具が1つ綺麗になった。続けるほど番号が上がる
    case pop(Int)
    /// 仕上げの前に埃が集まりはじめた
    case gather
    /// 集まった埃が弾けた
    case burst
    /// 猫をなでた
    case purr
}

/// 3D の部屋を動かす。計算は `Engine/` に任せ、ここは「時刻を与えると汚れ度を返す関数」を受け取って描くだけ
final class RoomStage {
    enum Mode: Equatable {
        /// 図面。区画のタイルだけが並ぶ
        case blueprint
        /// 図面から部屋が立ち上がる
        case assembling(Float)
        case live
    }

    enum Shot: Equatable {
        case overview, plan, blueprint
        /// ウィジェットに載せる正方形の写真。部屋は真ん中に置き、下に文字の分を空ける
        case photo
        /// 模様替え。少し高いところから見下ろす
        case remodel
        /// 猫に寄る。なでるときと、模様替えで猫を選ぶとき
        case cat
        /// 猫じゃらしで遊ぶ。猫が走り回れる広さを映す
        case play
        case focus(AreaKind)
        case garage
        /// ガレージの1種類に寄る
        case bin(TrashKind)
    }

    let root = Entity()
    let camera = PerspectiveCamera()
    let hud = StageHUD()

    /// 汚れ度の生値。描画のたびに呼ぶ
    var dirtiness: (AreaKind) -> Double = { _ in 0 }
    var hour: () -> Double = { 9 }
    var onEvent: (StageEvent) -> Void = { _ in }
    var onAssembled: () -> Void = {}
    var onCleaned: (AreaKind) -> Void = { _ in }
    /// 3D を描けるようになった。起動画面を外してよい
    var onReady: () -> Void = {}
    /// ガレージに置く種類と、いまの量
    var trash: () -> [TrashKind: GarageModel.State] = { [:] }
    var onCollected: () -> Void = {}
    var reduceMotion = false
    /// 掃除の曲の拍。鳴っていなければ nil
    var beat: () -> Float? = { nil }

    /// 記録する区画。外れた区画は白い模型のまま置く
    var tracked = Set(AreaKind.allCases)
    private(set) var mode: Mode = .blueprint
    private(set) var shot: Shot = .blueprint

    let kit: Kit
    private let device = MTLCreateSystemDefaultDevice()
    /// 綿ぼこり。集まってできる埃の玉（`DustBall`）を、そのまま小さくした形にする
    private let grainMeshes = [Float(1), 0.82, 0.62].enumerated().map { index, size in
        Sculpt.fluff(balls: 4 - index, size: size).makeMesh() ?? .generateBox(size: 0.02)
    }
    private let grainMaterials = [RGB(0xA29C94), RGB(0x928D86), RGB(0x7E7972)].map { shade in
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: shade.uiColor)
        material.roughness = 1.0
        material.metallic = 0.0
        return material
    }
    var model: RoomModel
    let blobShadow = ModelEntity()
    let garage: GarageModel
    let garageShadow = ModelEntity()
    private let backdrop: Backdrop
    /// 影を落とす範囲の中心
    var sunFocus: SIMD3<Float> = .zero
    /// ガレージに入ったあとは、回した向きを保つ
    private(set) var hasEnteredGarage = false

    /// 模様替えの間は埃と小物をしまい、家具だけを見せる
    var isRemodeling = false
    var selectedItem: UUID?
    let ring = ModelEntity()
    var grab: (id: UUID, height: Float, offset: SIMD2<Float>)?
    var rig: CameraRig
    private var zoom: Float = 1
    private var time: Float = 0
    /// 何フレーム目か。重い書き換えを数フレームに分けるのに使う
    private(set) var frame = 0
    var idleTime: Float = 0
    /// 首を振る強さ。0〜1
    private var sway: Float = 0
    private var isOrbiting = false
    private var lastCamera: SIMD3<Float> = .zero
    private var wasMoving = false

    private let sun = Entity()
    private let ibl = Entity()
    private var environments: (day: EnvironmentResource, night: EnvironmentResource)?
    var sky = Sky.at(hour: 9)
    private var isSkyReady = false
    /// 環境光に反映済みの、夜の割合と明るさ
    private var litAmbient: SIMD2<Float>?

    var states: [AreaKind: AreaState] = [:]
    private var tiles: [AreaKind: ModelEntity] = [:]
    var flakes: [Flake] = []
    var sparkles: [Sparkle] = []
    var confetti: [Confetti: MeshResource] = [:]
    var tool = CleaningTool.mop
    var toolParts: [CleaningTool: [Entity]] = [:]
    let toolBody = Entity()
    let toolHead = Entity()
    var toolHeading: Float = 0
    /// スポンジが輪を描く角度
    var scrubTurn: Float = 0
    /// 別の場所から経路に入ったときのずれ。すぐ 0 になる
    var toolOffset: SIMD3<Float> = .zero
    /// 掃除中の道のり。家具をよける計算が重いので、始めるときに一度だけ求める
    var sessionPath: [MopStep] = []
    var toolScale: Float = 0
    var toolTarget: SIMD3<Float> = .zero
    var toolVelocity: SIMD3<Float> = .zero
    var stroke: Stroke?
    /// 掃除中の一筆にかける時間
    nonisolated static let strokeSeconds: Float = 4
    /// 綺麗になったあとの一筆にかける時間。次の一筆（約10秒ごと）まで休ませない
    nonisolated static let shineSeconds: Float = 9.4
    /// 「終わった」を押してから弾けるまで
    nonisolated static let gatherSeconds = 0.95
    let ball: DustBall
    /// 猫と、猫のために部屋が覚えておくこと
    var corner: CatCorner
    /// 猫に寄る前の向きと、寄ったときの向き。寄っている間だけある
    private var detour: (from: Float, to: Float)?
    /// 弾けた瞬間の灯り
    let flare = PointLight()
    let shockwave: ModelEntity
    /// 輪が広がる半径。掃除した区画のまわりで消える
    var shockwaveReach: Float = 1
    /// 続けて綺麗にした家具の数。音階を上げるのに使う
    var popCount = 0
    /// 仕上げの光。1から0へ消える
    var glow: Float = 0
    /// 仕上げで一瞬寄って、弾けると戻る
    var punch: Float = 0
    var punchVelocity: Float = 0
    /// 掃除前の見た目を一時的に見せる
    var peek: (kind: AreaKind, level: Float)?
    /// 掃除中の区画。この間は、拭いた跡を戻さない
    var sessionKind: AreaKind?
    var isLastStroke = false
    /// 決めた時間が来て、綺麗にし終えてからの秒数。「終わった」を待つ間、拭き残しを出さない
    var sessionClean: Float?
    /// 家具が拍に乗る強さ。片付くほど大きくなる
    var groove: Float = 0
    var grooveTarget: Float = 0
    private var landed = Set<Int>()

    /// はじめの数枚は 3D の読み込みで止まりがちなので、描けてから知らせる
    private var warmUpFrames = 5
    var isReady: Bool { warmUpFrames == 0 }

    var currentZoom: Float { zoom }
    /// 拭き取る半径。縁がぼけるので、見える跡の幅は道具の頭（46cm）とほぼ同じになる
    let brushRadius: Float = 0.28
    private var tileColors: [AreaKind: RGB] = [:]
    private let dt60: Float = 1 / 60

    /// 埃の膜・粒・見えている汚れ度
    final class AreaState {
        let layer: DustLayer?
        var grains: [Grain] = []
        /// 表示中の汚れ度（生値）。目標へ滑らかに寄せる
        var shown: Float = 0
        var finish: Finish?
        init(layer: DustLayer?) { self.layer = layer }
    }

    struct Grain {
        let entity: ModelEntity
        let grain: DustGrain
        var isReleased = false
        var scale: Float = 0
    }

    /// 拭き終わったあと、残りが外へ晴れていく仕上げ
    struct Finish {
        let origin: SIMD2<Float>
        /// 埃を玉に集める時間
        let gather: Float
        var elapsed: Float = 0
        var hasBurst = false
        /// 波が通って跳ねた家具
        var hopped = Set<UUID>()
        /// 弾けたあとに広がる波の進み具合。1 で区画の端まで届く
        var wave: Float { (elapsed - gather) / 0.85 }
    }

    /// 埃の玉へ吸い込まれていく粒
    struct Flake {
        let entity: ModelEntity
        let kind: AreaKind
        let from: SIMD3<Float>
        let swing: SIMD3<Float>
        let duration: Float
        let size: Float
        let share: Float
        var delay: Float = 0
        var age: Float = 0
    }

    struct Sparkle {
        let entity: ModelEntity
        var home: SIMD3<Float>
        var velocity: SIMD3<Float>
        let gravity: Float
        let life: Float
        let spin: Float
        var delay: Float
        var age: Float = 0
        let size: Float
    }

    /// 道具の一筆。指で拭くときと、経路をなぞるときの両方で使う
    enum Stroke {
        case finger(AreaKind, last: SIMD3<Float>?)
        case route(AreaKind, points: [MopStep], elapsed: Float, duration: Float, index: Int, finishes: Bool)
    }

    /// 弾けて出てくるもの。何が出るかは、開けてみるまで分からない
    enum Confetti: CaseIterable {
        case star, petal, bubble, paper

        var colors: [RGB] {
            switch self {
            case .star: [RGB(0xFFE9A0), RGB(0xFFF7DC), RGB(0xFFC45C)]
            case .petal: [RGB(0xFFC2CC), RGB(0xFFDDE2), RGB(0xFF9FB0)]
            case .bubble: [RGB(0xBDEBFF), RGB(0xE4F8FF), RGB(0xD6D2FF)]
            case .paper: [RGB(0xFF7A5C), RGB(0xFFC94F), RGB(0x4CC3B5), RGB(0x7FB0FF), RGB(0xF5A8D0)]
            }
        }
    }

    // MARK: - 準備

    /// `kit` を渡すと、作り済みの形と材質を使い回す
    init(layout: RoomLayout, kit: Kit = Kit(), catKind: CatKind = .grayWhite) {
        self.kit = kit
        rig = CameraRig(pose: CameraPose(yaw: 0, pitch: .pi / 2, distance: 40, fov: 11, target: .zero, lift: 0))
        model = RoomModel(layout: layout, kit: kit)
        garage = GarageModel(kit: kit)
        ball = DustBall(kit: kit)
        backdrop = Backdrop(device: device)
        corner = CatCorner(cat: Cat(kind: catKind), heart: Self.heartMesh(kit))
        var ringPath = Path(ellipseIn: CGRect(x: -1, y: -1, width: 2, height: 2))
        ringPath.addPath(Path(ellipseIn: CGRect(x: -0.93, y: -0.93, width: 1.86, height: 1.86)))
        shockwave = ModelEntity(mesh: kit.extrude(Path(ringPath.cgPath.normalized(using: .evenOdd)), depth: 0.004))
        root.addChild(camera)
        camera.addChild(backdrop.entity)
        root.addChild(ball.entity)
        root.addChild(cat.entity)
        root.addChild(wand.entity)
        root.addChild(shockwave)
        root.addChild(flare)
        root.addChild(garage.root)
        flare.light.intensity = 0
        flare.light.attenuationRadius = 5
        flare.light.color = RGB(0xFFE3B0).uiColor
        shockwave.isEnabled = false
        shockwave.orientation = simd_quatf(angle: -.pi / 2, axis: [1, 0, 0])
        setUpLights()
        setUpTools()
        buildSparkleMesh()
        garage.onMoment = { [weak self] in self?.handle($0) }
        cat.onTouch = { [weak self] in self?.handle($0) }
        attachModel()
        applyMode()
    }

    /// 間取りを差し替える。汚れの見え方は引き継ぐ
    func load(_ layout: RoomLayout) {
        model.root.removeFromParent()
        for sparkle in sparkles { sparkle.entity.removeFromParent() }
        corner.forget()
        for flake in flakes { flake.entity.isEnabled = false }
        flakes = []
        sparkles = []
        stroke = nil
        ball.clear()
        grab = nil
        model = RoomModel(layout: layout, kit: kit, reusing: model)
        attachModel()
        applyMode()
        select(selectedItem)
        rig.goal = pose(for: shot)
    }

    private func attachModel() {
        root.addChild(model.root)
        if environments != nil { model.root.components.set(ImageBasedLightReceiverComponent(imageBasedLight: ibl)) }
        let b = model.bounds
        blobShadow.scale = [b.width * 2.5, 1, b.depth * 1.9]
        placeGarage()
        sun.components.set(DirectionalLightComponent.Shadow(
            shadowProjection: .fixed(zNear: 0.1, zFar: 34, orthographicScale: hypot(b.width, b.depth) * 0.68), depthBias: 1.2
        ))
        hud.anchors = hud.anchors.filter { model.zones[$0.key] != nil }
        setUpZones()
        model.root.addChild(toolBody)
        model.root.addChild(ring)
        buildTiles()
    }

    private func setUpLights() {
        sun.components.set(DirectionalLightComponent(color: .white, intensity: 4000))
        root.addChild(sun)

        root.addChild(ibl)
        if let day = Textures.environment(top: RGB(0xE4F0FA), horizon: RGB(0xF6F1E8), ground: RGB(0xB9AA98)),
           let night = Textures.environment(top: RGB(0x8F9AC4), horizon: RGB(0x7C82AA), ground: RGB(0x5A566A)),
           let dayEnvironment = try? EnvironmentResource(equirectangular: day),
           let nightEnvironment = try? EnvironmentResource(equirectangular: night) {
            environments = (dayEnvironment, nightEnvironment)
            root.components.set(ImageBasedLightReceiverComponent(imageBasedLight: ibl))
            garage.root.components.set(ImageBasedLightReceiverComponent(imageBasedLight: ibl))
        }

        if let blob = Textures.blob() {
            var material = UnlitMaterial()
            material.color = .init(tint: .white, texture: .init(blob))
            material.blending = .transparent(opacity: 1.0)
            // 部屋とガレージの影は同じ高さで重なる。奥行きを書き込むと、重なった所に境目とちらつきが出る
            material.writesDepth = false
            blobShadow.model = ModelComponent(mesh: .generatePlane(width: 1, depth: 1), materials: [material])
            blobShadow.position = [0, -0.62, 0]
            root.addChild(blobShadow)
            garageShadow.model = blobShadow.model
            garageShadow.scale = [GarageModel.size.x * 2.3, 1, GarageModel.size.y * 1.9]
            root.addChild(garageShadow)
        }
    }

    private func setUpZones() {
        let old = states
        states = [:]
        for kind in AreaKind.allCases {
            guard let area = model.zones[kind] else { continue }
            // 広さが変わっていない区画の膜と、作り済みの粒はそのまま使う
            var layer = old[kind]?.layer
            if layer?.fits(width: area.rect.width, depth: area.rect.depth) != true {
                layer = device.flatMap { DustLayer(kind: kind, width: area.rect.width, depth: area.rect.depth, device: $0) }
            }
            let state = AreaState(layer: layer)
            state.shown = old[kind]?.shown ?? 0
            if let layer {
                layer.entity.position = area.rect.center + [0, RoomModel.dustHeight, 0]
                model.root.addChild(layer.entity)
            }

            let count = Int(area.rect.width * area.rect.depth * 26)
            var spare = (old[kind]?.grains ?? [])[...]
            for grain in DustScatter.grains(for: kind, count: count) {
                let entity = spare.popFirst()?.entity ?? ModelEntity()
                entity.model = ModelComponent(mesh: grainMeshes[grain.variant], materials: [grainMaterials[grain.variant]])
                entity.position = restingPosition(of: grain, in: area)
                entity.orientation = simd_quatf(angle: grain.turn, axis: [0, 1, 0])
                // 小さすぎて影は見えないのに、数が多く、描く重さが倍近くになる
                entity.components.set(DynamicLightShadowComponent(castsShadow: false))
                entity.isEnabled = false
                model.root.addChild(entity)
                state.grains.append(Grain(entity: entity, grain: grain))
            }
            states[kind] = state
        }
    }

    private func buildTiles() {
        tiles = [:]
        tileColors = [:]
        for (kind, area) in model.zones {
            let tile = kit.slab(
                Kit.roundedRect(CGFloat(area.rect.width) - 0.1, CGFloat(area.rect.depth) - 0.1, 0.12),
                thickness: 0.06, Palette.tile(for: kind), at: area.rect.center + [0, 0.05, 0], rough: 0.7, in: model.root
            )
            tiles[kind] = tile
        }
    }

    // MARK: - モード

    func showBlueprint() {
        mode = .blueprint
        for state in states.values {
            state.shown = 0
            state.finish = nil
            state.layer?.reset()
        }
        for area in model.zones.values {
            for clutter in area.clutter { hide(clutter) }
        }
        applyMode()
        move(to: .blueprint, animated: false)
    }

    /// 図面から部屋を立ち上げる
    func assemble() {
        landed = []
        mode = .assembling(0)
        move(to: .overview, over: reduceMotion ? 0.3 : 1.5)
    }

    func showLive() {
        mode = .live
        applyMode()
        move(to: .overview, animated: false)
    }

    private func applyMode() {
        let isLive = mode == .live
        for piece in model.furniture {
            piece.entity.isEnabled = isLive
            piece.entity.scale = .one
            piece.entity.position = piece.home
            piece.entity.orientation = piece.facing
        }
        for tile in tiles.values { tile.isEnabled = mode == .blueprint }
        model.partitions.isEnabled = mode != .blueprint
    }

    // MARK: - カメラ

    func setViewSize(_ size: CGSize, sidePanel: CGFloat) {
        guard size.width > 0, size.height > 0, size != rig.viewSize || sidePanel != rig.sidePanel else { return }
        rig.viewSize = size
        rig.sidePanel = sidePanel
        rig.goal = pose(for: shot)
        rig.snap()
    }

    func move(to shot: Shot, over seconds: Float = 0.55, animated: Bool = true) {
        self.shot = shot
        zoom = 1
        idleTime = 0
        // 猫を見るために回り込んだ分は、離れるときに戻す。自分で回した向きは変えない
        if let detour, shot != .play {
            if abs(rig.goal.yaw - detour.to) < 0.001 { rig.goal.yaw = detour.from }
            self.detour = nil
        }
        let before = rig.goal.pitch > 1.4 ? nearest(0.62) : rig.goal.yaw
        rig.goal = pose(for: shot)
        if shot == .cat { detour = (before, rig.goal.yaw) }
        if hasEnteredGarage == isInGarage { rig.smoothTime = seconds } else { rig.travel(over: seconds) }
        hasEnteredGarage = isInGarage
        if !animated || reduceMotion { rig.snap() }
    }

    /// 横に広い画面の平面図は、左上の見出しと重ならないよう下げる
    func pose(for shot: Shot) -> CameraPose { rig.besidePanel(framing(shot), lift: shot == .plan ? -0.12 : 0) }

    private func framing(_ shot: Shot) -> CameraPose {
        let b = model.bounds, span = hypot(b.width, b.depth)
        // 斜めから見たときの横幅。台座のふちも含める
        let breadth = (b.width + 0.4) * cos(0.62) + (b.depth + 0.4) * sin(0.62) + 0.25
        switch shot {
        case .overview:
            // ガレージで回した向きは持ち帰らない。どちらへ移っても、同じ向きに着く
            let yaw = rig.goal.pitch > 1.4 || hasEnteredGarage ? nearest(0.62) : rig.goal.yaw
            let fov: Float = 26
            return CameraPose(
                yaw: yaw, pitch: 0.70, distance: rig.distance(toFitWidth: breadth, height: span + 0.5, fov: fov) * zoom,
                fov: fov, target: [0, 0.25, 0], lift: 0.03
            ).centered(on: outline(from: yaw))
        case .photo:
            let yaw: Float = 0.62
            return CameraPose(
                yaw: yaw, pitch: 0.70, distance: rig.distance(toFitWidth: breadth, height: span + 0.5, free: 0.86, fov: 26) * 1.24,
                fov: 26, target: [0, 0.25, 0], lift: 0.01
            ).centered(on: outline(from: yaw))
        case .remodel:
            let yaw = rig.goal.pitch > 1.4 ? nearest(0.62) : rig.goal.yaw
            let fov: Float = 26
            return CameraPose(
                yaw: yaw, pitch: 0.92, distance: rig.distance(toFitWidth: breadth, height: span + 0.6, free: 0.72, fov: fov) * zoom,
                fov: fov, target: [0, 0.2, 0], lift: 0.12
            ).centered(on: outline(from: yaw))
        case .cat, .play: return catPose(for: shot, turnsAside: detour == nil)
        case .plan, .blueprint:
            let fov: Float = 9
            return CameraPose(
                yaw: nearest(0), pitch: .pi / 2,
                distance: rig.distance(
                    toFitWidth: b.width + 1.0, height: b.depth + 0.4, free: shot == .plan ? (isRemodeling ? 0.46 : 0.60) : 0.54,
                    wideFree: shot == .plan ? 0.76 : 0.86, fov: fov
                ),
                fov: fov, target: .zero, lift: shot == .plan ? (isRemodeling ? 0.14 : 0.12) : 0.05
            )
        case .focus(let kind):
            guard let rect = model.zones[kind]?.rect else { return rig.goal }
            let fov: Float = 26, pitch: Float = 0.92
            let yaw = rig.goal.pitch > 1.4 ? nearest(0.62) : rig.goal.yaw
            let width = rect.width * abs(cos(yaw)) + rect.depth * abs(sin(yaw))
            let depth = rect.width * abs(sin(yaw)) + rect.depth * abs(cos(yaw))
            return CameraPose(
                yaw: yaw, pitch: pitch,
                distance: rig.distance(toFitWidth: width + 0.5, height: depth * sin(pitch) + 1.4, free: 0.55, fov: fov) * zoom,
                fov: fov, target: rect.center + [0, 0.3, 0], lift: 0.14
            )
        case .garage, .bin:
            return garagePose(for: shot) ?? rig.goal
        }
    }

    /// 建物の輪郭になる角。台座の四隅と、手前の1つを除いた壁の上の端
    private func outline(from yaw: Float) -> [SIMD3<Float>] {
        let half = SIMD2(model.bounds.width, model.bounds.depth) / 2 + 0.2
        let corners = [SIMD2<Float>(-1, -1), [1, -1], [1, 1], [-1, 1]].map { $0 * half }
        let near = corners.max { simd_dot($0, [sin(yaw), cos(yaw)]) < simd_dot($1, [sin(yaw), cos(yaw)]) }
        return corners.map { [$0.x, -0.4, $0.y] } + corners.filter { $0 != near }.map { [$0.x, RoomModel.wallHeight, $0.y] }
    }

    /// いまの向きから最短で回れる、同じ方角の角度
    func nearest(_ yaw: Float) -> Float {
        yaw + ((rig.goal.yaw - yaw) / (2 * .pi)).rounded() * 2 * .pi
    }

    func orbit(by delta: CGSize) {
        guard shot != .plan, shot != .blueprint, mode == .live else { return }
        isOrbiting = true
        idleTime = 0
        rig.smoothTime = 0.08
        rig.goal.yaw -= Float(delta.width) * 0.0075
        let range = CameraRig.pitchRange
        rig.goal.pitch = min(max(rig.goal.pitch + Float(delta.height) * 0.0055, range.lowerBound), range.upperBound)
        rig.goal.target = pose(for: shot).target
    }

    func endOrbit(velocity: CGSize) {
        guard isOrbiting else { return }
        isOrbiting = false
        rig.smoothTime = 0.42
        rig.goal.yaw -= Float(velocity.width) * 0.0011
        let range = CameraRig.pitchRange
        rig.goal.pitch = min(max(rig.goal.pitch + Float(velocity.height) * 0.0005, range.lowerBound), range.upperBound)
        rig.goal.target = pose(for: shot).target
    }

    func setZoom(_ value: Float) {
        guard mode == .live, shot != .plan else { return }
        zoom = min(max(value, CameraRig.zoomRange.lowerBound), CameraRig.zoomRange.upperBound)
        idleTime = 0
        rig.smoothTime = 0.12
        rig.goal.distance = pose(for: shot).distance
    }

    // MARK: - タップ判定

    /// 画面の点が指す区画。長方形を高さぶん押し出した箱との交差を見る
    func area(at point: CGPoint) -> AreaKind? {
        let ray = rig.ray(at: point)
        var best: (kind: AreaKind, distance: Float)?
        for (kind, area) in model.zones {
            let rect = area.rect
            let height = mode == .blueprint ? 0.08 : max(area.kind.height, 0.05)
            let a = (SIMD3(rect.minX, 0, rect.minZ) - ray.origin) / ray.direction
            let b = (SIMD3(rect.maxX, height, rect.maxZ) - ray.origin) / ray.direction
            let near = simd_reduce_max(simd_min(a, b)), far = simd_reduce_min(simd_max(a, b))
            if near <= far, far > 0, near < best?.distance ?? .infinity { best = (kind, near) }
        }
        return best?.kind
    }

    /// 区画の中で指が触れている場所。家具の上面を優先する
    func hit(_ point: CGPoint, in area: ZoneModel) -> SIMD3<Float>? {
        let ray = rig.ray(at: point)
        guard ray.direction.y < -0.01 else { return nil }
        var best: SIMD3<Float>?
        for piece in model.furniture {
            for surface in piece.surfaces {
                let p = ray.origin + ray.direction * ((surface.y - ray.origin.y) / ray.direction.y)
                guard area.rect.contains(p.x, p.z), p.y > best?.y ?? -1 else { continue }
                let local = piece.local(p.x, p.z)
                if surface.contains(local.x, local.y) { best = p }
            }
        }
        if let best { return best }
        var p = ray.origin + ray.direction * ((RoomModel.dustHeight - ray.origin.y) / ray.direction.y)
        let rect = area.rect, slack: Float = 0.45
        guard p.x > rect.minX - slack, p.x < rect.maxX + slack, p.z > rect.minZ - slack, p.z < rect.maxZ + slack
        else { return nil }
        p.x = min(max(p.x, rect.minX), rect.maxX)
        p.z = min(max(p.z, rect.minZ), rect.maxZ)
        return p
    }

    // MARK: - 毎フレーム

    func tick(_ delta: Float) {
        let dt = min(delta, 1 / 20)
        time += dt
        idleTime += dt
        frame += 1

        tickCamera(dt)
        tickGarage(dt)
        tickSky(dt)
        tickAssembly(dt)
        tickWalls(dt)
        tickRoute(dt)
        for kind in AreaKind.allCases { tickArea(kind, dt) }
        // どの区画にも入っていない家具は汚れない
        for piece in model.furniture where piece.zone == nil {
            for part in piece.parts { part.apply(level: 0, clay: 0, flash: piece.flash) }
        }
        tickFurniture(dt)
        tickTool(dt)
        tickFlakes(dt)
        ball.tick(dt, beat: beat(), isCalm: reduceMotion)
        tickSparkles(dt)
        tickBurst(dt)
        tickCat(dt)
        tickAnchors()

        if !isReady {
            warmUpFrames -= 1
            if isReady { onReady() }
        }
    }

    /// いまの汚れと時刻に、途中の動きを見せずに合わせる。写真を撮るときに使う
    func settle() {
        warmUpFrames = 6
        isSkyReady = false
        while !isReady { tick(1 / 60) }
        // 小物と綿ぼこりは、汚れに少し遅れて出てくる
        for _ in 0..<40 { tick(1 / 20) }
        cat.arrive()
        tick(1 / 60)
    }

    private func tickCamera(_ dt: Float) {
        rig.step(dt)
        var pose = rig.pose
        // 触っていない間はゆっくり首を振り、奥行きを感じさせる
        let isResting = mode == .live && (shot == .overview || shot == .garage) && !reduceMotion
        // 触った瞬間に 0 へ戻すと、部屋がカクッと動く
        sway += ((isResting ? Ease.smooth(2, 6, idleTime) : 0) - sway) * (1 - exp(-dt * 8))
        pose.yaw += sin(time * 0.32) * 0.045 * sway
        // 埃が集まる間はじわりと寄り、弾けた瞬間に引く
        camera.camera.fieldOfViewInDegrees = pose.fov * (1 - 0.075 * ball.tension - 0.08 * punch)
        camera.camera.fieldOfViewOrientation = .vertical
        camera.camera.near = 0.5
        camera.camera.far = 200
        camera.position = pose.position
        camera.orientation = pose.orientation
        backdrop.fit(fov: camera.camera.fieldOfViewInDegrees, aspect: Float(rig.viewSize.width / max(rig.viewSize.height, 1)))
    }

    private func tickSky(_ dt: Float) {
        let average = isInGarage || tracked.isEmpty ? 0 : tracked.reduce(Float(0)) { $0 + capped(states[$1]?.shown ?? 0) } / Float(tracked.count)
        // 図面は時刻によらず朝の光で見せる。部屋が立ち上がるときに、いまの時刻の光へ移る
        let target = mode == .blueprint ? Sky.at(hour: 8.5) : Sky.at(hour: hour()).dulled(average)
        sky = isSkyReady ? sky.mixed(target, 1 - exp(-dt * 3.2)) : target
        isSkyReady = true

        sun.orientation = simd_quatf(from: [0, 0, 1], to: sky.sunDirection)
        sun.position = sunFocus + sky.sunDirection * 14
        sun.components[DirectionalLightComponent.self]?.color = sky.sunColor.uiColor
        sun.components[DirectionalLightComponent.self]?.intensity = sky.sunIntensity * (1 - average * 0.35) * (1 + 0.55 * glow * glow)
        let ambient = SIMD2(Ease.clamp(sky.night), sky.ambient + 0.7 * glow * glow)
        if let environments, litAmbient.map({ simd_distance($0, ambient) > 0.0005 }) ?? true {
            litAmbient = ambient
            ibl.components.set(ImageBasedLightComponent(source: .blend(environments.day, environments.night, ambient.x), intensityExponent: ambient.y))
        }
        for (index, lamp) in (isInGarage ? garage.lamps : model.lamps).enumerated() {
            let level = mode == .blueprint ? 0 : sky.lamp
            lamp.shine(index < (glow > 0 ? 7 : 8) ? lamp.intensity * level : 0)
            lamp.glow(level)
        }
        // SwiftUI 側の再評価を抑えるため、見て分かる差が出たときだけ渡す
        let shift = simd_reduce_max(simd_abs(sky.top.v - hud.sky.top.v)) + simd_reduce_max(simd_abs(sky.bottom.v - hud.sky.bottom.v))
        if shift > 0.006 || abs(sky.night - hud.sky.night) > 0.02 { hud.sky = sky }
        backdrop.paint(hud.sky, size: rig.viewSize)
    }

    private func tickWalls(_ dt: Float) {
        let toCamera = rig.pose.orientation.act([0, 0, 1])
        let horizontal = simd_length(SIMD2(toCamera.x, toCamera.z))
        var rise: Float = 1
        if mode == .blueprint { rise = 0 }
        if case .assembling(let t) = mode { rise = Ease.outBack(Ease.clamp((t - 0.15) / 0.9), 1.1) }
        for wall in model.walls + garage.walls {
            let facing = simd_dot(wall.normal, toCamera)
            // 真上に近づくほど、どの壁も低くして図面に近づける
            let cut = Ease.smooth(0.16, -0.12, facing) * Ease.smooth(0.12, 0.5, horizontal)
            let height = (0.055 + 0.945 * cut) * rise
            wall.entity.isEnabled = height > 0.002
            wall.entity.scale = [1, max(height, 0.002), 1]
        }
        model.partitions.isEnabled = rise > 0.01
        model.partitions.scale = [1, max(rise, 0.002), 1]
    }

    /// 家具が区画の順に落ちてくる
    private func tickAssembly(_ dt: Float) {
        guard case .assembling(var t) = mode else { return }
        t += reduceMotion ? dt * 6 : dt
        mode = .assembling(t)

        var index = 0
        var end: Float = 0
        for (order, kind) in AreaKind.allCases.enumerated() {
            let start = 0.5 + Float(order) * 0.34
            if let tile = tiles[kind] {
                let fade = Ease.clamp((t - start) / 0.35)
                tile.isEnabled = fade < 1
                tile.scale = SIMD3(repeating: 1 - Ease.inOut(fade))
            }
            for (i, piece) in model.furniture.filter({ $0.zone == kind }).enumerated() {
                drop(piece, at: t - start - Float(i) * 0.085, index: index)
                index += 1
                end = max(end, start + Float(i) * 0.085)
            }
        }
        for (i, piece) in model.furniture.filter({ $0.zone == nil }).enumerated() {
            drop(piece, at: t - end - Float(i) * 0.06, index: index)
            index += 1
        }
        if t > end + 1.2 {
            mode = .live
            applyMode()
            for tile in tiles.values { tile.scale = .one }
            onAssembled()
        }
    }

    private func drop(_ piece: Furniture, at t: Float, index: Int) {
        piece.entity.isEnabled = t > 0
        guard t > 0 else { return }
        let fall = Ease.outBounce(Ease.clamp(t / 0.72))
        piece.entity.position = piece.home + [0, (1 - fall) * 1.7, 0]
        piece.entity.scale = SIMD3(repeating: max(0.01, Ease.outBack(Ease.clamp(t / 0.42), 1.4)))
        piece.groundContact()
        if t > 0.26, landed.insert(index).inserted { onEvent(.land) }
    }

    private func tickAnchors() {
        for (kind, area) in model.zones {
            let isFlat = shot == .plan || shot == .blueprint
            guard let point = rig.project(area.rect.center + [0, isFlat ? 0.1 : area.kind.height + 0.35, 0]) else { continue }
            let old = hud.anchors[kind] ?? .zero
            if abs(old.x - point.x) + abs(old.y - point.y) > 0.4 { hud.anchors[kind] = point }
        }
        // 区画の編集は SwiftUI 側の図形で行う。真上から見た部屋の範囲を渡す
        if shot == .plan, rig.pose.pitch > 1.55, abs(rig.pose.yaw - rig.goal.yaw) < 0.01, let a = rig.project([model.bounds.minX, 0, model.bounds.minZ]), let b = rig.project([model.bounds.maxX, 0, model.bounds.maxZ]) {
            let rect = CGRect(x: a.x, y: a.y, width: b.x - a.x, height: b.y - a.y)
            let old = hud.planRect
            if abs(old.minX - rect.minX) + abs(old.minY - rect.minY) + abs(old.maxX - rect.maxX) + abs(old.maxY - rect.maxY) > 0.3 { hud.planRect = rect }
        }
        if isRemodeling {
            let isMoving = simd_distance(camera.position, lastCamera) > 0.002
            if wasMoving, !isMoving { hud.restCount += 1 }
            wasMoving = isMoving
            lastCamera = camera.position
        }
        if shot != .plan, hud.planRect != .zero { hud.planRect = .zero }
        guard mode == .blueprint else { return }
        for (kind, tile) in tiles {
            // 選んだタイルは浮き、外したタイルは沈んで色が抜ける
            let isOn = tracked.contains(kind)
            let y: Float = isOn ? 0.05 : -0.02
            tile.position.y += (y - tile.position.y) * (1 - exp(-dt60 * 10))
            let color = isOn ? Palette.tile(for: kind) : RGB(0xDDD8CE)
            if tileColors[kind] != color {
                tileColors[kind] = color
                var material = PhysicallyBasedMaterial()
                material.baseColor = .init(tint: color.uiColor)
                material.roughness = 0.7
                material.metallic = 0.0
                tile.model?.materials = [material]
            }
        }
    }
}
