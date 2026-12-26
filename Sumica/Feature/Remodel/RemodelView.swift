import SwiftUI

/// 模様替えの間、部屋の上に重ねる操作
struct RemodelView: View {
    let model: RemodelViewModel
    let hud: StageHUD
    let onComplete: () -> Void
    @Environment(\.ink) private var ink
    @Environment(\.dynamicTypeSize) private var typeSize
    /// 読み終えて閉じた案内
    @State private var closedGuidance: String?

    var body: some View {
        ZStack {
            if model.tool == .zones { ZoneEditor(remodel: model, hud: hud).transition(.opacity) }
            VStack(spacing: 12) {
                header
                Spacer()
                RemodelCard(remodel: model).layoutPriority(1)
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 8)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                RoundGlassButton(symbol: "arrow.uturn.backward", label: Copy.undo) { model.undo() }
                    .disabled(!model.canUndo)
                    .opacity(model.canUndo ? 1 : 0.45)
                Spacer()
                Button(action: onComplete) { Text(Copy.complete).frame(minWidth: 88) }
                    .buttonStyle(WarmButtonStyle())
                    .fixedSize()
            }
            guidance
                .animation(.easeInOut(duration: 0.25), value: model.guidance)
                .padding(.leading, 8)
        }
        .padding(.top, 8)
    }

    /// 文字が大きいときは区画に重なるので、読んだら閉じられるようにする。言葉が変われば、また出る
    @ViewBuilder private var guidance: some View {
        let isLarge = typeSize.isAccessibilitySize
        if !isLarge || closedGuidance != model.guidance {
            HStack(alignment: .top, spacing: 4) {
                Text(model.guidance)
                    .font(.ui(15))
                    .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                    .foregroundStyle(ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .contentTransition(.opacity)
                if isLarge {
                    Button { closedGuidance = model.guidance } label: {
                        Image(systemName: "xmark").font(.system(size: 15, weight: .semibold)).frame(width: 44, height: 44).contentShape(.circle)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Copy.close)
                }
            }
            .sceneCaption()
        }
    }
}

// MARK: - 下段のカード

private struct RemodelCard: View {
    let remodel: RemodelViewModel
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // 家具を選んでいる間は、部屋を隠さないようカードを低くする
            if remodel.item == nil { toolPicker.padding(.horizontal, 16) }
            switch remodel.tool {
            case .furniture:
                if let item = remodel.item { ItemEditor(remodel: remodel, item: item) } else { catalog }
            case .zones: zones
            }
        }
        .padding(.vertical, 16)
        .frame(maxWidth: 480)
        .glassEffect(.regular, in: .rect(cornerRadius: 34))
        .clipShape(.rect(cornerRadius: 34))
        .animation(.spring(duration: 0.35, bounce: 0.15), value: remodel.selectedItem)
        .animation(.spring(duration: 0.35, bounce: 0.15), value: remodel.tool)
    }

    private var toolPicker: some View {
        HStack(spacing: 4) {
            ForEach(RemodelViewModel.Tool.allCases, id: \.self) { tool in
                let isOn = remodel.tool == tool
                Button { remodel.setTool(tool) } label: {
                    Text(tool.label)
                        .font(.ui(15))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .foregroundStyle(isOn ? AnyShapeStyle(Palette.ink.color) : AnyShapeStyle(.primary.opacity(0.7)))
                        .background(isOn ? Palette.warmth.color : .clear, in: .capsule)
                        .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .padding(4)
        .background(.primary.opacity(0.06), in: .capsule)
    }

    private var catalog: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(FurnitureKind.allCases, id: \.self) { kind in
                    Button { remodel.add(kind) } label: {
                        ChipLabel(symbol: kind.symbol, name: kind.name, fits: !typeSize.isAccessibilitySize)
                            .frame(minWidth: 76, maxWidth: typeSize.isAccessibilitySize ? nil : 76, minHeight: 78)
                            .background(Color.softFill, in: .rect(cornerRadius: 20))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Copy.place(kind.name))
                }
            }
            .padding(.horizontal, 16)
        }
        .scrollIndicators(.hidden)
    }

    private var zones: some View {
        VStack(alignment: .leading, spacing: 14) {
            // 標準の大きさなら5つが並ぶ。それより大きいと名前が入らないので、横に流す
            if typeSize > .large {
                ScrollView(.horizontal) { zoneChips(fits: false).padding(.horizontal, 16) }.scrollIndicators(.hidden)
            } else {
                zoneChips(fits: true).padding(.horizontal, 16)
            }
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(RoomLayout.Preset.allCases) { preset in
                        Button { remodel.apply(preset) } label: {
                            HStack(spacing: 10) {
                                PlanThumbnail(layout: preset.layout).frame(width: 34, height: 34)
                                Text(preset.name).font(.ui(13))
                            }
                            .padding(.horizontal, 12)
                            .frame(minHeight: 52)
                            .background(Color.softFill, in: .rect(cornerRadius: 18))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Copy.preset(preset.name))
                    }
                }
                .padding(.horizontal, 16)
            }
            .scrollIndicators(.hidden)
        }
    }

    private func zoneChips(fits: Bool) -> some View {
        HStack(spacing: 6) {
            ForEach(AreaKind.allCases, id: \.self) { kind in
                let isOn = remodel.layout.zone(kind) != nil
                Button { remodel.toggleZone(kind) } label: {
                    ChipLabel(symbol: isOn ? "checkmark" : "plus", name: kind.displayName, fits: fits)
                        .frame(minWidth: fits ? nil : 64, maxWidth: fits ? .infinity : nil, minHeight: 60)
                        .foregroundStyle(isOn ? Palette.tile(for: kind).labelColor : .primary)
                        .background(isOn ? Palette.tile(for: kind).color : .softFill, in: .rect(cornerRadius: 18))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(kind.displayName)
                .accessibilityAddTraits(isOn ? .isSelected : [])
                .accessibilityHint(isOn ? Copy.removeZone : Copy.addZone)
            }
        }
    }
}

private struct ChipLabel: View {
    let symbol: String
    let name: String
    /// 決まった幅に縮めて収めるか。しないときは名前の長さに合わせて広がる
    let fits: Bool

    var body: some View {
        VStack(spacing: 7) {
            Image(systemName: symbol).font(.system(size: 20)).frame(height: 24)
            Text(name).font(.ui(11)).lineLimit(1).minimumScaleFactor(fits ? 0.65 : 1).fixedSize(horizontal: !fits, vertical: false)
        }
        .padding(.horizontal, fits ? 4 : 12)
        .padding(.vertical, 8)
        .contentShape(Rectangle())
    }
}

/// 間取りの縮図
private struct PlanThumbnail: View {
    let layout: RoomLayout

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width / CGFloat(layout.width), size.height / CGFloat(layout.depth))
            let origin = CGPoint(x: (size.width - CGFloat(layout.width) * scale) / 2, y: (size.height - CGFloat(layout.depth) * scale) / 2)
            let room = CGRect(origin: origin, size: CGSize(width: CGFloat(layout.width) * scale, height: CGFloat(layout.depth) * scale))
            context.fill(Path(roundedRect: room, cornerRadius: 3), with: .color(.primary.opacity(0.18)))
            for zone in layout.zones {
                let rect = CGRect(
                    x: origin.x + CGFloat(zone.x) * scale, y: origin.y + CGFloat(zone.z) * scale,
                    width: CGFloat(zone.width) * scale, height: CGFloat(zone.depth) * scale
                ).insetBy(dx: 0.7, dy: 0.7)
                context.fill(Path(roundedRect: rect, cornerRadius: 2), with: .color(Palette.tile(for: zone.kind).color))
            }
        }
        .accessibilityHidden(true)
    }
}

private struct ItemEditor: View {
    let remodel: RemodelViewModel
    let item: RoomLayout.Item

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(item.kind.name, systemImage: item.kind.symbol).font(.ui(19))
                Spacer()
                Button { remodel.select(nil) } label: {
                    Image(systemName: "xmark").font(.system(size: 15, weight: .semibold)).frame(width: 44, height: 44).contentShape(.circle)
                }
                .buttonStyle(.plain)
                .opacity(0.6)
                .accessibilityLabel(Copy.deselect)
            }
            .padding(.leading, 22)
            .padding(.trailing, 12)
            if let standard = item.kind.defaultSwatch {
                ScrollView(.horizontal) {
                    HStack(spacing: 2) {
                        ForEach(Palette.swatches.indices, id: \.self) { index in
                            let isOn = (item.swatch ?? standard) == index
                            Button { remodel.paint(index) } label: {
                                Circle()
                                    .fill(Palette.swatches[index].color)
                                    .overlay { Circle().strokeBorder(.primary.opacity(0.15)) }
                                    .frame(width: 32, height: 32)
                                    .padding(4)
                                    .overlay { if isOn { Circle().strokeBorder(Palette.warmth.color, lineWidth: 3) } }
                                    .frame(width: 44, height: 44)
                                    .contentShape(.circle)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(Copy.swatch(index + 1))
                            .accessibilityAddTraits(isOn ? .isSelected : [])
                        }
                    }
                    .padding(.horizontal, 16)
                }
                .scrollIndicators(.hidden)
            }
            ButtonRow {
                Button { remodel.turnQuarter() } label: { Label(Copy.rotate, systemImage: "rotate.left") }
                Button { remodel.removeSelected() } label: { Label(Copy.putAway, systemImage: "archivebox") }
            }
            .buttonStyle(SoftButtonStyle())
            .padding(.horizontal, 16)
        }
    }
}

// MARK: - 区画の編集

/// 真上から見た 3D の部屋に、同じ縮尺の図形を重ねる
private struct ZoneEditor: View {
    let remodel: RemodelViewModel
    let hud: StageHUD

    /// つかんでいる区画と、つかんでからの指の動き
    @State private var held: (kind: AreaKind, translation: CGSize)?
    @State private var roomStart: SIMD2<Float>?
    /// 指が触れている間だけ true。着信などで操作が打ち切られると、`onEnded` を待たずに false に戻る
    @GestureState private var isTouching = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let space = "plan"

    var body: some View {
        GeometryReader { _ in
            let rect = hud.planRect
            if rect.width > 1 {
                let layout = remodel.draft ?? remodel.layout
                let scale = rect.width / CGFloat(remodel.layout.width)
                // 広さを変えている間は、中心をそろえたまま描く
                let size = CGSize(width: CGFloat(layout.width) * scale, height: CGFloat(layout.depth) * scale)
                let room = CGRect(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2, width: size.width, height: size.height)
                ZStack {
                    RoundedRectangle(cornerRadius: 6)
                        .fill(Palette.ink.color.opacity(remodel.draft == nil ? 0.10 : 0.35))
                        .strokeBorder(.white.opacity(0.9), lineWidth: 2)
                        .contentShape(Rectangle())
                        .onTapGesture { remodel.selectZone(nil) }
                        .accessibilityHidden(true)
                        .frame(width: size.width, height: size.height)
                        .position(x: room.midX, y: room.midY)
                    ForEach(layout.zones, id: \.kind) { zone in tile(zone, room, scale) }
                    if held == nil, let kind = remodel.selectedZone, let zone = layout.zone(kind) {
                        ForEach(RemodelViewModel.Corner.all, id: \.self) { corner in handle(zone, corner, room, scale) }
                    }
                    wallHandle(isWidth: true, layout, room, scale)
                    wallHandle(isWidth: false, layout, room, scale)
                }
            }
        }
        // 区画の中に収まる大きさで止める。名前は下のカードにも並ぶ
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .coordinateSpace(.named(Self.space))
        .ignoresSafeArea()
        .onChange(of: isTouching) { if !isTouching, held != nil || roomStart != nil || remodel.draft != nil { finish() } }
    }

    private func frame(_ zone: RoomLayout.Zone, _ room: CGRect, _ scale: CGFloat) -> CGRect {
        CGRect(
            x: room.minX + CGFloat(zone.x) * scale, y: room.minY + CGFloat(zone.z) * scale,
            width: CGFloat(zone.width) * scale, height: CGFloat(zone.depth) * scale
        )
    }

    private func meters(_ translation: CGSize, _ scale: CGFloat) -> SIMD2<Float> {
        [Float(translation.width / scale), Float(translation.height / scale)]
    }

    /// 区画の1枚。つかんでいる間は指に付いて浮き、離すと収まる場所を点線で示す
    @ViewBuilder
    private func tile(_ zone: RoomLayout.Zone, _ room: CGRect, _ scale: CGFloat) -> some View {
        let place = frame(zone, room, scale)
        let isHeld = held?.kind == zone.kind
        let original = frame(remodel.layout.zone(zone.kind) ?? zone, room, scale)
        let rect = isHeld ? original.offsetBy(dx: held?.translation.width ?? 0, dy: held?.translation.height ?? 0) : place
        let isOn = remodel.selectedZone == zone.kind
        let isPartner = remodel.partner == zone.kind
        if isHeld {
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(.white, style: StrokeStyle(lineWidth: 2.5, dash: [7, 5]))
                .padding(1.5)
                .frame(width: place.width, height: place.height)
                .position(x: place.midX, y: place.midY)
                .animation(motion, value: zone)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        RoundedRectangle(cornerRadius: 12)
            .fill(Palette.tile(for: zone.kind).color.opacity(isOn ? 0.86 : 0.66))
            .strokeBorder(isOn || isPartner ? Palette.warmth.color : .white.opacity(0.75), lineWidth: isOn || isPartner ? 3 : 1.5)
            .overlay {
                VStack(spacing: 3) {
                    Text(zone.kind.displayName).font(.ui(14))
                    if isOn { Text("\(size(zone.width))×\(size(zone.depth))m").font(.ui(11)).monospacedDigit() }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .tagSurface()
                .padding(4)
            }
            .padding(1.5)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 3, coordinateSpace: .named(Self.space))
                    .updating($isTouching) { _, state, _ in state = true }
                    .onChanged { value in
                        if held == nil { remodel.selectZone(zone.kind) }
                        // 2本目の指が別の区画に触れても、最初の1枚だけを動かす
                        guard held == nil || held?.kind == zone.kind else { return }
                        held = (zone.kind, value.translation)
                        let finger = SIMD2(Float((value.location.x - room.minX) / scale), Float((value.location.y - room.minY) / scale))
                        remodel.moveZone(zone.kind, by: meters(value.translation, scale), finger: finger)
                    }
                    .onEnded { _ in if held?.kind == zone.kind { finish() } }
            )
            .onTapGesture { remodel.selectZone(isOn ? nil : zone.kind) }
            .frame(width: rect.width, height: rect.height)
            .shadow(color: .black.opacity(isHeld ? 0.35 : 0), radius: 12, y: 6)
            .position(x: rect.midX, y: rect.midY)
            .animation(isHeld ? nil : motion, value: zone)
            .zIndex(isHeld ? 1 : 0)
            .accessibilityElement()
            .accessibilityLabel(Copy.zoneSize(zone.kind.displayName, size(zone.width), size(zone.depth)))
            .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
            .accessibilityActions {
                ForEach(remodel.layout.zones.map(\.kind).filter { $0 != zone.kind }, id: \.self) { other in
                    Button(Copy.swapAction(other.displayName)) { remodel.swapZones(zone.kind, other) }
                }
            }
    }

    private var motion: Animation? { reduceMotion ? nil : .snappy(duration: 0.28) }

    private func handle(_ zone: RoomLayout.Zone, _ corner: RemodelViewModel.Corner, _ room: CGRect, _ scale: CGFloat) -> some View {
        let rect = frame(zone, room, scale)
        // 区画の中をつかむ余地を残すため、角の少し外に置く
        let outset: CGFloat = 8
        return Circle()
            .fill(Palette.warmth.color)
            .strokeBorder(.white, lineWidth: 2.5)
            .frame(width: 22, height: 22)
            .shadow(color: .black.opacity(0.25), radius: 3, y: 1)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 1, coordinateSpace: .named(Self.space))
                    .updating($isTouching) { _, state, _ in state = true }
                    .onChanged { value in remodel.stretchZone(zone.kind, corner: corner, by: meters(value.translation, scale)) }
                    .onEnded { _ in finish() }
            )
            .position(
                x: corner.isRight ? rect.maxX + outset : rect.minX - outset,
                y: corner.isBottom ? rect.maxY + outset : rect.minY - outset
            )
            .accessibilityLabel(Copy.corner(zone.kind.displayName, isRight: corner.isRight, isBottom: corner.isBottom))
    }

    private func wallHandle(isWidth: Bool, _ layout: RoomLayout, _ room: CGRect, _ scale: CGFloat) -> some View {
        let value = isWidth ? layout.width : layout.depth
        return Capsule()
            .fill(.white)
            .frame(width: isWidth ? 7 : 52, height: isWidth ? 52 : 7)
            .shadow(color: .black.opacity(0.3), radius: 3, y: 1)
            .frame(width: isWidth ? 44 : 88, height: isWidth ? 88 : 44)
            .overlay(alignment: isWidth ? .bottom : .trailing) {
                Text("\(size(value))m")
                    .font(.ui(12))
                    .monospacedDigit()
                    .fixedSize()
                    .tagSurface()
                    .offset(x: isWidth ? -10 : 30, y: isWidth ? 8 : 0)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 1, coordinateSpace: .named(Self.space))
                    .updating($isTouching) { _, state, _ in state = true }
                    .onChanged { gesture in
                        let origin = roomStart ?? [layout.width, layout.depth]
                        roomStart = origin
                        // 部屋は中心から左右へ同じだけ広がるので、指の動きの2倍が広さの変化になる
                        let delta = meters(gesture.translation, scale) * 2
                        remodel.resizeRoom(width: isWidth ? origin.x + delta.x : origin.x, depth: isWidth ? origin.y : origin.y + delta.y)
                    }
                    .onEnded { _ in finish() }
            )
            .position(x: isWidth ? room.maxX + 18 : room.midX, y: isWidth ? room.midY : room.maxY + 18)
            .accessibilityElement()
            .accessibilityLabel(isWidth ? Copy.roomWidth : Copy.roomDepth)
            .accessibilityValue(Copy.meters(size(value)))
            .accessibilityAdjustableAction { direction in
                let step: Float = direction == .increment ? 0.2 : -0.2
                remodel.resizeRoom(width: layout.width + (isWidth ? step : 0), depth: layout.depth + (isWidth ? 0 : step))
                remodel.endDraft()
            }
    }

    private func finish() {
        withAnimation(motion) {
            remodel.endDraft()
            held = nil
        }
        roomStart = nil
    }

    private func size(_ value: Float) -> String { String(format: "%.1f", value) }
}
