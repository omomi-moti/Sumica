import Testing
@testable import Sumica

struct CleaningToolTests {
    @Test func 水回りだけスポンジで掃除する() {
        #expect(AreaKind.allCases.filter { $0.tool == .sponge } == AreaKind.allCases.filter(\.isWet))
    }

    @Test func どの道具にも出番がある() {
        #expect(Set(AreaKind.allCases.map(\.tool)) == Set(CleaningTool.allCases))
    }
}
