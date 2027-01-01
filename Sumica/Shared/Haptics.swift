import UIKit

/// 触覚。拭いている間の細かい振動は間引き、うるさくしない
final class Haptics {
    private let soft = UIImpactFeedbackGenerator(style: .soft)
    private let light = UIImpactFeedbackGenerator(style: .light)
    private let heavy = UIImpactFeedbackGenerator(style: .heavy)
    private var lastTick = Date.distantPast
    private var charge: Task<Void, Never>?

    func play(_ event: StageEvent) {
        switch event {
        case .tick, .wipe:
            let now = Date()
            guard now.timeIntervalSince(lastTick) > 0.08 else { return }
            lastTick = now
            soft.impactOccurred(intensity: 0.35)
        case .land: light.impactOccurred(intensity: 0.6)
        case .begin: soft.impactOccurred(intensity: 0.7)
        case .pop: light.impactOccurred(intensity: 0.8)
        case .gather: gather()
        case .purr: purr()
        case .burst:
            charge?.cancel()
            heavy.impactOccurred(intensity: 1)
        }
    }

    /// 弾けるまで、だんだん強く、細かく震える
    private func gather() {
        heavy.prepare()
        charge = Task {
            let steps = 12
            for step in 0..<steps {
                let t = Double(step) / Double(steps)
                soft.impactOccurred(intensity: 0.2 + 0.7 * t)
                try? await Task.sleep(for: .seconds(Double(RoomStage.gatherSeconds) / Double(steps)))
                if Task.isCancelled { return }
            }
        }
    }

    /// のどを鳴らすような、小さく続く震え
    private func purr() {
        Task {
            let steps = 14
            for step in 0..<steps {
                soft.impactOccurred(intensity: step.isMultiple(of: 2) ? 0.45 : 0.28)
                try? await Task.sleep(for: .seconds(Double(RoomStage.purrSeconds) / Double(steps)))
            }
        }
    }
}
