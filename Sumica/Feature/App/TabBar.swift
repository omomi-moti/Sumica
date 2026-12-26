import SwiftUI

/// 部屋とガレージの切り替え。3D を画面いっぱいに見せたまま重ねるので、標準の `TabView` は使わない
struct TabBar: View {
    let app: AppViewModel
    @Namespace private var selection

    var body: some View {
        HStack(spacing: 4) {
            button(.room, Copy.roomTab, symbol: "bed.double.fill", hasDot: false)
            button(.garage, Copy.garageTab, symbol: "door.garage.closed", hasDot: app.garage.hasTask)
        }
        // 標準のタブバーと同じく文字は広げすぎず、長押しで大きく見せる
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .padding(5)
        .glassEffect(.regular, in: .capsule)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isTabBar)
        .sensoryFeedback(.selection, trigger: app.tab)
    }

    private func button(_ tab: AppViewModel.Tab, _ title: String, symbol: String, hasDot: Bool) -> some View {
        let isOn = app.tab == tab
        return Button { app.select(tab) } label: {
            VStack(spacing: 2) {
                Image(systemName: symbol)
                    .font(.system(size: 18, weight: .semibold))
                    .frame(height: 22)
                    .overlay(alignment: .topTrailing) {
                        if hasDot { Circle().fill(Palette.tomato.color).frame(width: 9, height: 9).offset(x: 7, y: -1) }
                    }
                Text(title).font(.ui(12))
            }
            .foregroundStyle(isOn ? Palette.ink.color : .primary)
            .frame(width: 104, height: 48)
            .background { if isOn { Capsule().fill(Palette.warmth.color).matchedGeometryEffect(id: "tab", in: selection) } }
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue(hasDot ? Copy.garageTabDue : "")
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityShowsLargeContentViewer { Label(title, systemImage: symbol) }
    }
}
