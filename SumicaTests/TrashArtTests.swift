import Foundation
import RealityKit
import Testing
@testable import Sumica

/// ウィジェットに載せるごみの絵を、ガレージの 3D から書き出す道具。
/// 形を変えたときだけ、書き出す先を `TEST_RUNNER_TRASH_ART` に入れて動かす
@MainActor
struct TrashArtTests {
    private nonisolated static let folder = ProcessInfo.processInfo.environment["TRASH_ART"]

    @Test(.enabled(if: folder != nil), arguments: TrashKind.allCases)
    func ごみの絵を書き出す(kind: TrashKind) async throws {
        let root = Entity(), props = TrashProps(kit: Kit())
        // 小さくても見分けられる量にする。燃えるごみは、箱から袋が1つのぞくくらい
        let fill: Float = switch kind {
        case .burnable: 0.41
        case .plastic: 0.72
        case .paper: 0.6
        case .bottles, .nonBurnable: 0.98
        }
        for piece in props.container(kind, in: root) { piece.tick(0, fill: fill, snap: true) }
        let image = try await ArtStudio.draw(root, yaw: 0.62, pitch: 0.50, distance: 6, pixels: 1440)
        try ArtStudio.write(image, to: try #require(Self.folder), name: "trash-\(kind.rawValue)")
    }
}
