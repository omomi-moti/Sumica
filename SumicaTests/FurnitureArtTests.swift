import Foundation
import RealityKit
import Testing
import simd
@testable import Sumica

/// 家具の絵と、対応表の `docs/furniture.md` を書き出す道具。
/// 家具を足したときや、形・色・表の値を変えたときに、`Sumica/Assets.xcassets/Furniture` の絶対パスを `TEST_RUNNER_FURNITURE_ART` に入れて動かす
@MainActor
struct FurnitureArtTests {
    private nonisolated static let folder = ProcessInfo.processInfo.environment["FURNITURE_ART"]
    /// 確かめるときだけ、大きく書き出す
    private nonisolated static let side = Int(ProcessInfo.processInfo.environment["FURNITURE_ART_SIDE"] ?? "") ?? 200
    private static let kit = Kit()

    @Test(.enabled(if: folder != nil), arguments: FurnitureKind.allCases)
    func 家具の絵を書き出す(kind: FurnitureKind) async throws {
        let piece = FurnitureBuilder(kit: Self.kit).make(.init(kind, .zero)), root = Entity()
        piece.contact?.removeFromParent()
        // 背を向けて使う椅子は、座る側を見せる
        piece.entity.orientation = simd_quatf(angle: kind.family == .chair ? .pi : 0, axis: [0, 1, 0])
        root.addChild(piece.entity)
        let bounds = root.visualBounds(relativeTo: nil), reach = simd_length(bounds.extents) / 2
        let image = try await ArtStudio.draw(root, yaw: 0.55, pitch: kind.isFlat ? 0.85 : 0.42, distance: reach / tan(.pi / 18) * 1.08, shadow: reach * 1.2, pixels: Self.side * 4)
        try ArtStudio.writeAsset(try ArtStudio.fitted(image, side: Self.side, inset: Self.side / 25), to: try #require(Self.folder), name: kind.picture)
    }

    /// 手で書くと実際とずれるので、表（`FurnitureKind.spec`）から作る。書き出していなければここで落ちる
    @Test func 対応表が表の中身と同じ() throws {
        let file = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "docs/furniture.md")
        if Self.folder != nil { try Self.document.write(to: file, atomically: true, encoding: .utf8) }
        let written = try? String(contentsOf: file, encoding: .utf8)
        #expect(written == Self.document, "家具の表を変えたら、絵と対応表を書き出し直す（docs/architecture.md §3）")
    }

    private static var document: String {
        let head = """
        # 家具の対応表

        **手で直さない。** `Sumica/Engine/FurnitureKind.swift` の表から書き出している。直し方は [architecture.md](architecture.md) §3。

        全部で\(FurnitureKind.allCases.count)個。高さは、つかむときの当たり判定に使う値。最初の色は `Palette.swatches` の番号で、「—」は色を変えられない。


        """
        return head + FurnitureFamily.allCases.map(section).joined(separator: "\n")
    }

    private static func section(_ family: FurnitureFamily) -> String {
        var lines = ["## \(family.spec.name)（`\(family)`）", ""]
        if let home = family.spec.home { lines += ["足すと「\(home.displayName)」に置かれる。", ""] }
        if family.spec.catSits { lines += ["猫が乗る。", ""] }
        lines += ["| 絵 | 名前 | コードと記録での名前 | 幅 × 奥行き × 高さ（cm） | 最初の色 |", "|---|---|---|---|---|"]
        lines += family.variants.map(row)
        return lines.joined(separator: "\n") + "\n"
    }

    private static func row(_ kind: FurnitureKind) -> String {
        let sides: [Float] = [kind.footprint.x, kind.footprint.y, kind.height]
        let size: String = sides.map { String(Int(($0 * 100).rounded())) }.joined(separator: " × ")
        let color: String = kind.defaultSwatch.map(String.init) ?? "—"
        let picture = "<img src=\"../Sumica/Assets.xcassets/Furniture/\(kind.picture).imageset/\(kind.picture).png\" width=\"72\">"
        return "| \(picture) | \(kind.name) | `\(kind.rawValue)` | \(size) | \(color) |"
    }
}
