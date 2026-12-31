import CoreGraphics
import Foundation
import Observation
import simd

/// 模様替え。間取りの変更はすべてここを通り、1手ずつ元に戻せる
@Observable
final class RemodelViewModel {
    enum Tool: CaseIterable {
        case furniture, zones, cat

        var label: String {
            switch self {
            case .furniture: Copy.furnitureTab
            case .zones: Copy.zonesTab
            case .cat: Copy.catTab
            }
        }
    }

    struct Corner: Hashable {
        let isRight: Bool
        let isBottom: Bool
        static let all = [false, true].flatMap { right in [false, true].map { Corner(isRight: right, isBottom: $0) } }
    }

    static let itemLimit = 40

    private(set) var layout: RoomLayout
    /// 区画や壁をつかんでいる間の下書き。離したときに 3D へ反映する
    private(set) var draft: RoomLayout?
    /// いま離すと場所が入れ替わる相手
    private(set) var partner: AreaKind?
    private(set) var tool: Tool = .furniture
    private(set) var selectedItem: UUID?
    private(set) var selectedZone: AreaKind?
    /// 置けなかったときなどの短い案内
    private var note: String?
    private var history: [RoomLayout] = []
    /// 描けた分から並ぶ、猫の顔
    private(set) var portraits: [CatKind: CGImage] = [:]
    /// 選んだ後の案内は、その猫の性格を伝える
    private var hasChosenCat = false

    @ObservationIgnored private let stage: RoomStage
    @ObservationIgnored private let room: RoomStore
    private let settings: SettingsStore
    /// 始める前の記録。途中で保存しても、外した区画を戻せば元の記録に戻る
    @ObservationIgnored private var before: RoomRecord?
    /// つかむ直前の間取り。離したときに変わっていれば1手として積む
    @ObservationIgnored private var held: RoomLayout?
    @ObservationIgnored private var heldTurn: Float = 0
    @ObservationIgnored private var noteTask: Task<Void, Never>?

    init(room: RoomStore, settings: SettingsStore, stage: RoomStage) {
        self.room = room
        self.settings = settings
        self.stage = stage
        layout = room.layout
    }

    /// 画面の上に出す案内。置けなかったときは、その理由を優先する
    var guidance: String {
        if let note { return note }
        return switch tool {
        case .furniture: item == nil ? Copy.furnitureHint : Copy.selectedHint
        case .zones:
            if let partner { Copy.swapHint(partner.displayName) } else { selectedZone == nil ? Copy.zonesHint : Copy.zoneHint }
        case .cat: hasChosenCat ? Copy.catNature(cat) : Copy.catHint
        }
    }

    /// 猫を選んでいる間は、見えていない家具を戻さない
    var canUndo: Bool { !history.isEmpty && tool != .cat }
    var item: RoomLayout.Item? { layout.items.first { $0.id == selectedItem } }

    // MARK: - 始める・終える

    func begin() {
        // 完了したあとに開き直しても、間取りがそのままなら続きから元に戻せる
        if layout != room.layout { history = [] }
        layout = room.layout
        before = room.record
        note = nil
        stage.isRemodeling = true
        setTool(.furniture)
    }

    func end() {
        select(nil)
        selectedZone = nil
        draft = nil
        partner = nil
        held = nil
        stage.isRemodeling = false
    }

    func save() {
        settle()
        room.apply(layout, over: before)
    }

    /// 指の操作が途中で打ち切られても、そこまでの変更を1手として積む
    private func settle() {
        endDraft()
        settleHeld()
    }

    /// 部屋の記録を消したあと、3D の間取りも最初に戻す
    func reset() {
        layout = room.layout
        history = []
        end()
        stage.load(layout)
    }

    func setTool(_ next: Tool) {
        settle()
        tool = next
        select(nil)
        selectedZone = nil
        switch next {
        case .furniture: stage.move(to: .remodel, over: 0.45)
        case .zones: stage.move(to: .plan, over: 0.32)
        case .cat: stage.showCat()
        }
    }

    func undo() {
        settle()
        guard let last = history.popLast() else { return }
        let needsRebuild = last.zones != layout.zones || last.width != layout.width || last.depth != layout.depth
        layout = last
        if needsRebuild { stage.load(last) } else { stage.applyItems(last) }
        if let selectedItem, piece(selectedItem) == nil { select(nil) } else { stage.select(selectedItem) }
        if let selectedZone, layout.zone(selectedZone) == nil { self.selectedZone = nil }
        stage.onEvent(.land)
    }

    func apply(_ preset: RoomLayout.Preset) {
        commit(preset.layout, rebuilds: true)
        select(nil)
        selectedZone = nil
    }

    private func commit(_ next: RoomLayout, rebuilds: Bool) {
        guard next != layout else { return }
        history.append(layout)
        if history.count > 60 { history.removeFirst() }
        layout = next
        if rebuilds { stage.load(next) } else { stage.applyItems(next) }
        stage.onEvent(.land)
    }

    private func say(_ text: String) {
        note = text
        noteTask?.cancel()
        noteTask = Task {
            try? await Task.sleep(for: .seconds(3))
            if !Task.isCancelled { note = nil }
        }
    }

    // MARK: - 家具

    private func piece(_ id: UUID) -> Int? { layout.items.firstIndex { $0.id == id } }

    func select(_ id: UUID?) {
        selectedItem = id
        stage.select(id)
    }

    func tap(at point: CGPoint) {
        if tool == .cat { _ = stage.petCat(at: point) }
        guard tool == .furniture else { return }
        let id = stage.item(at: point)
        if id != nil { stage.onEvent(.tick) }
        select(id)
    }

    /// 敷物は面積が広く、部屋を回そうとした指が当たりやすい。選んだあとだけ動かせる
    func beginDrag(at point: CGPoint) -> Bool {
        guard tool == .furniture, let id = stage.item(at: point, preferring: selectedItem), let index = piece(id),
              id == selectedItem || !layout.items[index].kind.isFlat else { return false }
        settleHeld()
        held = layout
        select(id)
        stage.beginMove(id, at: point)
        return true
    }

    func drag(to point: CGPoint) {
        guard let selectedItem, let index = piece(selectedItem), let target = stage.moveTarget(at: point) else { return }
        let before = layout.items[index]
        var item = before
        item.x = target.x
        item.z = target.y
        item = layout.settled(item)
        guard item != before else { return }
        // 壁に吸い付いた瞬間だけ、指に返す
        if (item.x != target.x && before.x != item.x) || (item.z != target.y && before.z != item.z) { stage.onEvent(.tick) }
        layout.items[index] = item
        stage.applyItems(layout)
    }

    func endDrag() {
        stage.endMove()
        settleHeld()
    }

    private func settleHeld() {
        if let held, held != layout { history.append(held) }
        held = nil
    }

    func beginTurn() -> Bool {
        guard let item else { return false }
        // 片方の指で先につかんでいたら、移動と回転をまとめて1手にする
        if held == nil { held = layout }
        heldTurn = item.turn
        return true
    }

    /// 二本指で回す。15°ごとに止まる
    func turn(by radians: Float) {
        guard let selectedItem, let index = piece(selectedItem) else { return }
        let step = Float.pi / 12
        let turn = ((heldTurn + radians) / step).rounded() * step
        guard abs(turn - layout.items[index].turn) > 0.001 else { return }
        layout.items[index].turn = turn
        layout.items[index] = layout.settled(layout.items[index], wallSnap: 0)
        stage.applyItems(layout)
        stage.onEvent(.tick)
    }

    func endTurn() { settleHeld() }

    func turnQuarter() { change { $0.turn = (($0.turn / (.pi / 2)).rounded(.down) + 1) * .pi / 2 } }
    func paint(_ swatch: Int) { change { $0.swatch = swatch } }
    func nudge(_ id: UUID, _ delta: SIMD2<Float>) {
        select(id)
        change {
            $0.x += delta.x
            $0.z += delta.y
        }
    }

    private func change(_ edit: (inout RoomLayout.Item) -> Void) {
        guard let selectedItem, let index = piece(selectedItem) else { return }
        var next = layout
        edit(&next.items[index])
        next.items[index] = next.settled(next.items[index], wallSnap: 0)
        commit(next, rebuilds: false)
        stage.select(selectedItem)
    }

    func add(_ kind: FurnitureKind) {
        guard layout.items.count < Self.itemLimit else { return say(Copy.tooMany(Self.itemLimit)) }
        var next = layout
        let item = next.openSpot(for: kind)
        next.items.append(item)
        commit(next, rebuilds: false)
        select(item.id)
    }

    func removeSelected() {
        guard let selectedItem else { return }
        var next = layout
        next.items.removeAll { $0.id == selectedItem }
        select(nil)
        commit(next, rebuilds: false)
    }

    // MARK: - 猫

    var cat: CatKind { settings.cat }

    func choose(_ kind: CatKind) {
        hasChosenCat = true
        guard kind != cat else { return }
        settings.cat = kind
        stage.wearCat(kind)
        stage.onEvent(.tick)
    }

    func drawPortraits() async {
        let left = CatKind.allCases.filter { portraits[$0] == nil }
        guard !left.isEmpty else { return }
        await CatPortraits.draw(left) { portraits[$0] = $1 }
    }

    // MARK: - 区画

    func selectZone(_ kind: AreaKind?) { selectedZone = kind }

    func toggleZone(_ kind: AreaKind) {
        var next = layout
        if next.zone(kind) != nil {
            guard next.zones.count > 1 else { return say(Copy.lastZone) }
            next.zones.removeAll { $0.kind == kind }
            selectedZone = nil
            if before?.areas.contains(where: { $0.kind == kind }) == true { say(Copy.zoneRemoved(kind)) }
        } else {
            guard next.addZone(kind) else { return say(Copy.noSpace) }
            next = layout.refitted(to: next)
            next.furnish(kind)
            selectedZone = kind
        }
        commit(next, rebuilds: true)
    }

    /// つかんだ区画を動かす。`finger` は部屋の左奥から測った指の位置（メートル）
    func moveZone(_ kind: AreaKind, by delta: SIMD2<Float>, finger: SIMD2<Float>) {
        let next = layout.moving(kind, by: delta, finger: finger)
        if next.partner != partner {
            partner = next.partner
            stage.onEvent(next.partner == nil ? .tick : .begin)
        }
        show(next.layout)
    }

    func swapZones(_ kind: AreaKind, _ other: AreaKind) {
        commit(layout.refitted(to: layout.swapping(kind, other)), rebuilds: true)
    }

    func stretchZone(_ kind: AreaKind, corner: Corner, by delta: SIMD2<Float>) {
        show(layout.stretching(kind, isRight: corner.isRight, isBottom: corner.isBottom, by: delta))
    }

    func resizeRoom(width: Float, depth: Float) {
        let width = RoomLayout.snap(width), depth = RoomLayout.snap(depth)
        let next = layout.resized(width: width, depth: depth)
        let isStuck = (next.width > width + 0.05 && width >= RoomLayout.widthRange.lowerBound)
            || (next.depth > depth + 0.05 && depth >= RoomLayout.depthRange.lowerBound)
        if isStuck { say(Copy.roomIsFull) }
        show(next)
    }

    private func show(_ next: RoomLayout) {
        guard next != draft ?? layout else { return }
        draft = next
        if partner == nil { stage.onEvent(.tick) }
    }

    func endDraft() {
        if let draft { commit(layout.refitted(to: draft), rebuilds: true) }
        draft = nil
        partner = nil
    }
}
