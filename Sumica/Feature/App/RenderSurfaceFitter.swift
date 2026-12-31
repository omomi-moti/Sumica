import RealityKit
import SwiftUI
import UIKit

/// `RealityView` の描画面を、いまの画面の大きさと、描く細かさに合わせ直す。
///
/// iOS の `RealityView` は中で `ARView` を使う。画面を回すと `ARView` の大きさは変わるが、
/// その中の描画面は最初の大きさのまま残り、3D と、重ねた名札や指の位置がずれる（iOS 26.1 で確認）。
/// `RealityView` を作り直す方法は、1回おきに何も描かれなくなるので使えない
struct RenderSurfaceFitter: UIViewRepresentable {
    let size: CGSize
    let detail: RenderDetail

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        let size = size, scale = detail.scale(native: context.environment.displayScale)
        Task { if let window = view.window { Self.fit(size, scale: scale, in: window) } }
    }

    private static func fit(_ size: CGSize, scale: CGFloat, in view: UIView) {
        if view is ARView {
            if view.contentScaleFactor != scale { view.contentScaleFactor = scale }
            for surface in view.subviews where surface.frame.size != size {
                surface.frame = CGRect(origin: .zero, size: size)
                // 画素数も変えないと、前の縦横比の絵が引き伸ばされる
                guard let layer = surface.layer as? CAMetalLayer else { continue }
                let scale = layer.contentsScale
                layer.drawableSize = CGSize(width: size.width * scale, height: size.height * scale)
            }
        } else {
            view.subviews.forEach { fit(size, scale: scale, in: $0) }
        }
    }
}
