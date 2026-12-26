import SwiftUI
import UIKit

extension View {
    /// 端末の外観（ライト / ダーク）に従わせる。
    /// 部屋の画面は空の明るさで明暗を上書きしていて、開いたシートにもそれが移るため、シートに付ける
    func followsSystemAppearance() -> some View { modifier(SystemAppearance()) }
}

private struct SystemAppearance: ViewModifier {
    @Environment(\.scenePhase) private var phase
    @State private var colorScheme = Self.current

    func body(content: Content) -> some View {
        content
            .preferredColorScheme(colorScheme)
            // コントロールセンターなどで切り替えて戻ってきたとき
            .onChange(of: phase) { colorScheme = Self.current }
    }

    /// シーンやウインドウの値は `preferredColorScheme` に上書きされるので、画面の値を読む
    private static var current: ColorScheme {
        let scene = UIApplication.shared.connectedScenes.lazy.compactMap { $0 as? UIWindowScene }.first
        return scene?.screen.traitCollection.userInterfaceStyle == .dark ? .dark : .light
    }
}
