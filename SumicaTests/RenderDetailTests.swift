import Foundation
import Testing
@testable import Sumica

struct RenderDetailTests {
    private func detail(after heats: ProcessInfo.ThermalState...) -> RenderDetail {
        heats.reduce(into: RenderDetail()) { $0.update(for: $1) }
    }

    @Test func ふだんは画面の本来の細かさで描く() {
        #expect(RenderDetail().scale(native: 3) == 3)
        #expect(detail(after: .nominal, .fair).scale(native: 3) == 3)
    }

    @Test(arguments: [ProcessInfo.ThermalState.serious, .critical]) func 熱くなったら下げる(heat: ProcessInfo.ThermalState) {
        #expect(detail(after: heat).scale(native: 3) == 2)
    }

    @Test func 冷めきるまで戻さない() {
        #expect(detail(after: .serious, .fair).isReduced)
        #expect(!detail(after: .serious, .fair, .nominal).isReduced)
    }

    @Test func 粗くなりすぎない() {
        #expect(detail(after: .critical).scale(native: 2) == 1.5)
        #expect(detail(after: .critical).scale(native: 1) == 1)
    }
}
