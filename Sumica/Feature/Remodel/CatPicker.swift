import SwiftUI

/// 部屋の猫を選ぶ。選ぶと、部屋にいる猫がその場で着替える
struct CatPicker: View {
    let remodel: RemodelViewModel
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ScrollViewReader { scroll in
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 8) {
                    ForEach(CatKind.allCases) { chip($0).id($0) }
                }
                .padding(.horizontal, 16)
            }
            .scrollIndicators(.hidden)
            .onAppear { scroll.scrollTo(remodel.cat, anchor: .center) }
        }
        .task { await remodel.drawPortraits() }
    }

    private func chip(_ kind: CatKind) -> some View {
        let isOn = remodel.cat == kind, isLarge = typeSize.isAccessibilitySize
        return Button { remodel.choose(kind) } label: {
            VStack(spacing: 6) {
                portrait(kind)
                    .frame(width: 72, height: 72)
                    .clipShape(.rect(cornerRadius: 18))
                    .padding(3)
                    .overlay { if isOn { RoundedRectangle(cornerRadius: 21).strokeBorder(Palette.warmth.color, lineWidth: 3) } }
                Text(Copy.cat(kind))
                    .font(.ui(11))
                    .lineLimit(1)
                    .minimumScaleFactor(isLarge ? 1 : 0.65)
                    .fixedSize(horizontal: isLarge, vertical: false)
            }
            .frame(minWidth: 78, maxWidth: isLarge ? nil : 78)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Copy.cat(kind))
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    @ViewBuilder private func portrait(_ kind: CatKind) -> some View {
        if let image = remodel.portraits[kind] {
            Image(decorative: image, scale: 3).resizable().interpolation(.high).scaledToFill().transition(.opacity)
        } else {
            Color.softFill
        }
    }
}
