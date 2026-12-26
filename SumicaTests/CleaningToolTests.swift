import Testing
@testable import Sumica

struct CleaningToolTests {
    @Test func 水を使う場所だけスポンジで掃除する() {
        #expect(AreaKind.allCases.filter { $0.tool == .sponge } == AreaKind.allCases.filter { $0.isWet || $0 == .kitchen })
    }

    @Test func どの道具にも出番がある() {
        #expect(Set(AreaKind.allCases.map(\.tool)) == Set(CleaningTool.allCases))
    }
}
