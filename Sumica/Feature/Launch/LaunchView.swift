import SwiftUI

/// 起動画面の続き。システムの起動画面（`LaunchLogo`）とまったく同じ絵で始まり、
/// 部屋の用意ができたら、ほうきをひと掃きして部屋に溶ける
struct LaunchView: View {
    let isReady: Bool
    let onFinish: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Sweep {
        var angle = 0.0
        var sparkle = 1.0
    }

    var body: some View {
        ZStack {
            Color(.launchBackground)
            Image(.launchHouse)
            KeyframeAnimator(initialValue: Sweep(), trigger: isReady && !reduceMotion) { sweep in
                ZStack {
                    Image(.launchBroom)
                        // 柄の上の端を持って掃く
                        .rotationEffect(.degrees(sweep.angle), anchor: UnitPoint(x: 0.5, y: 0.29))
                    Image(.launchSparkle)
                        .scaleEffect(sweep.sparkle, anchor: UnitPoint(x: 0.5, y: 0.45))
                        .opacity(min(1, sweep.sparkle))
                }
            } keyframes: { _ in
                KeyframeTrack(\.angle) {
                    CubicKeyframe(13, duration: 0.15)
                    CubicKeyframe(-13, duration: 0.20)
                    CubicKeyframe(0, duration: 0.17)
                }
                KeyframeTrack(\.sparkle) {
                    CubicKeyframe(0.86, duration: 0.24)
                    SpringKeyframe(1.08, duration: 0.18, spring: .snappy)
                    CubicKeyframe(1, duration: 0.12)
                }
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
        .task(id: isReady) {
            guard isReady else { return }
            if !reduceMotion { try? await Task.sleep(for: .seconds(0.56)) }
            onFinish()
        }
    }
}
