import SwiftUI

/// 足せる家具の一覧。まず種類で並べ、形違いのある種類は、押すとその中から選べる
struct FurnitureCatalog: View {
    /// 開いている種類。置いたあとも同じ所へ戻れるように、呼び出し側で覚えておく
    @Binding var opened: FurnitureFamily?
    let add: (FurnitureKind) -> Void

    /// 直前に開いていた種類。一覧に戻ったとき、左端からではなくそこを見せる
    @State private var last: FurnitureFamily?

    var body: some View {
        ScrollViewReader { reader in
            chips.onAppear { if opened == nil, let last { reader.scrollTo(last, anchor: .center) } }
        }
        // 種類を開いたら、左端から見せる
        .id(opened)
        .transition(.opacity)
    }

    private var chips: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                if let opened {
                    Button { open(nil) } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 17, weight: .semibold))
                            .frame(minWidth: 44, maxHeight: .infinity)
                            .background(Color.softFill, in: .rect(cornerRadius: 20))
                            .contentShape(.rect(cornerRadius: 20))
                    }
                    .accessibilityLabel(Copy.backToCatalog)
                    ForEach(opened.variants, id: \.self) { kind in
                        Button { add(kind) } label: { FurnitureChip(kind: kind, name: kind.name) }
                            .accessibilityLabel(Copy.place(kind.name))
                    }
                } else {
                    ForEach(FurnitureFamily.allCases, id: \.self) { family in
                        let name = family.spec.name, variants = family.variants
                        Button { variants.count > 1 ? open(family) : add(variants[0]) } label: {
                            FurnitureChip(kind: variants[0], name: name, count: variants.count)
                        }
                        .accessibilityLabel(variants.count > 1 ? Copy.choose(name, from: variants.count) : Copy.place(name))
                    }
                }
            }
            // 戻るボタンの高さを、隣の家具に揃える
            .fixedSize(horizontal: false, vertical: true)
            .buttonStyle(.plain)
            .padding(.horizontal, 16)
        }
        .scrollIndicators(.hidden)
    }

    private func open(_ family: FurnitureFamily?) {
        if let opened { last = opened }
        withAnimation(.easeInOut(duration: 0.2)) { opened = family }
    }
}

private struct FurnitureChip: View {
    let kind: FurnitureKind
    let name: String
    /// 選べる形の数。1つだけなら出さない
    var count = 1
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let isLarge = typeSize.isAccessibilitySize
        VStack(spacing: 4) {
            Image(kind.picture).resizable().scaledToFit().frame(width: 58, height: 58)
            Text(name).font(.ui(11)).lineLimit(1).minimumScaleFactor(isLarge ? 1 : 0.65).fixedSize(horizontal: isLarge, vertical: false)
        }
        .padding(.horizontal, isLarge ? 12 : 4)
        .padding(.vertical, 8)
        .frame(minWidth: 84, maxWidth: isLarge ? nil : 84)
        .overlay(alignment: .topTrailing) {
            if count > 1 {
                Text(count, format: .number)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Palette.ink.color)
                    .frame(minWidth: 18, minHeight: 18)
                    .background(Palette.warmth.color, in: .circle)
                    .padding(6)
            }
        }
        .background(Color.softFill, in: .rect(cornerRadius: 20))
        .contentShape(.rect(cornerRadius: 20))
    }
}

extension FurnitureKind {
    /// 一覧に出す絵の名前。3D から書き出したもの（`FurnitureArtTests`）
    var picture: String { "furniture-\(rawValue)" }
}
