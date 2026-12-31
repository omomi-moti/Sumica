import CoreGraphics
import Foundation
import RealityKit
import simd

/// 空と照り返しの光。朝・昼・夕・夜の4枚の絵のうち、いまの時刻に近い2枚を混ぜて照らす。
/// 向きによって色と明るさが違うので、影の側にも形が残る
final class Ambience {
    let entity = Entity()
    /// 反映済みの、時刻と明るさ
    private var shown: SIMD2<Float>?

    /// `Sky.phase` の順。作るのに時間がかかるので、写真を撮るときの部屋とも使い回す
    private static let sources: [EnvironmentResource] = [
        picture(top: 0xA9C4E4, horizon: 0xE9D6C4, ground: 0xB08A66, key: (0xFFD9B0, [0.9, 0.5, 0.3], 1.6), fill: (0x9FC0F0, [-0.6, 0.5, -0.7], 0.5)),
        picture(top: 0xC4DDF2, horizon: 0xE6E4DC, ground: 0xB89672, key: (0xFFF6E4, [0.4, 0.9, 0.5], 1.5), fill: (0xB5D3F5, [-0.7, 0.4, -0.6], 0.5)),
        picture(top: 0x8E8CC4, horizon: 0xE8A88C, ground: 0xA06A4E, key: (0xFF9A5C, [-0.9, 0.35, 0.1], 2.4), fill: (0x7F8CD8, [0.7, 0.5, 0.4], 0.5)),
        picture(top: 0x4A5C9C, horizon: 0x454C80, ground: 0x3A2E38, key: (0x8FA8FF, [0.6, 0.7, 0.4], 0.9), fill: (0xFFB070, [-0.4, 0.2, -0.8], 0.25)),
    ].compactMap { $0.flatMap { try? EnvironmentResource(equirectangular: $0) } }

    func light(_ root: Entity) {
        guard Self.sources.count == 4 else { return }
        root.components.set(ImageBasedLightReceiverComponent(imageBasedLight: entity))
    }

    /// `exponent` は明るさ（2 の指数）。設定し直すと描画の準備がやり直しになるので、変わったときだけにする
    func update(phase: Float, exponent: Float) {
        let turn = phase - (phase / 4).rounded(.down) * 4, next = SIMD2(turn, exponent)
        guard Self.sources.count == 4, shown.map({ simd_distance($0, next) > 0.0005 }) ?? true else { return }
        shown = next
        let index = min(Int(turn), 3)
        entity.components.set(ImageBasedLightComponent(
            source: .blend(Self.sources[index], Self.sources[(index + 1) % 4], turn - Float(index)), intensityExponent: exponent
        ))
    }

    private typealias Glow = (color: UInt32, direction: SIMD3<Float>, power: Float)

    /// 空・地平線・床からの照り返しに、窓明かり（`key`）と反対側の弱い光（`fill`）を足した、全方位の絵。
    /// 明るい所は白を超えるので、小数で持つ
    private static func picture(top: UInt32, horizon: UInt32, ground: UInt32, key: Glow, fill: Glow) -> CGImage? {
        func linear(_ hex: UInt32) -> SIMD3<Float> { let v = RGB(hex).v; return SIMD3(pow(v.x, 2.2), pow(v.y, 2.2), pow(v.z, 2.2)) }
        let width = 128, height = 64
        let up = linear(top), side = linear(horizon), down = linear(ground)
        let glows = [(key, Float(0.55)), (fill, 0.3)].map { (linear($0.color) * $0.power, simd_normalize($0.direction), $1) }
        var pixels = [Float16](repeating: 1, count: width * height * 4)
        for y in 0..<height {
            let polar = (Float(y) + 0.5) / Float(height) * .pi, tall = cos(polar)
            let base = tall > 0 ? simd_mix(side, up, SIMD3(repeating: pow(tall, 0.6))) : simd_mix(side, down, SIMD3(repeating: pow(-tall, 0.5)))
            for x in 0..<width {
                // 絵の真ん中が -z、右へ行くほど +x
                let turn = (Float(x) + 0.5) / Float(width) * 2 * .pi
                let direction = SIMD3<Float>(sin(polar) * -sin(turn), tall, sin(polar) * cos(turn))
                var color = base
                for (light, center, edge) in glows { color += light * Ease.smooth(edge, 0.95, simd_dot(direction, center)) }
                for i in 0..<3 { pixels[(y * width + x) * 4 + i] = Float16(color[i]) }
            }
        }
        let info = CGImageAlphaInfo.noneSkipLast.rawValue | CGBitmapInfo.floatComponents.rawValue | CGBitmapInfo.byteOrder16Little.rawValue
        guard let data = CGDataProvider(data: pixels.withUnsafeBytes { Data($0) } as CFData), let space = CGColorSpace(name: CGColorSpace.extendedLinearSRGB) else { return nil }
        return CGImage(
            width: width, height: height, bitsPerComponent: 16, bitsPerPixel: 64, bytesPerRow: width * 8, space: space,
            bitmapInfo: CGBitmapInfo(rawValue: info), provider: data, decode: nil, shouldInterpolate: true, intent: .defaultIntent
        )
    }
}

/// 夜に部屋を照らす光。灯りの数だけ光源を置くと1つごとに画面全体が重くなるので、明るい順に決まった数だけ照らす。
/// 選ばれなかった灯りも、傘は光って見える
final class LampLight {
    /// 同時に照らす数。増やすと夜の部屋が重くなる
    nonisolated static let limit = 3

    struct Spot: Equatable {
        var position: SIMD3<Float>
        var color: SIMD3<Float>
        var intensity: Float
        var radius: Float
    }

    let root = Entity()
    private let sources = (0..<limit).map { _ in Entity() }
    private var shown = [Spot?](repeating: nil, count: limit)

    init() { for source in sources { root.addChild(source) } }

    /// `level` は点き具合。`space` は、灯りを置いた部屋
    func update(_ lamps: [Lamp], level: Float, in space: Entity) {
        let spots = level > 0 ? Self.spots(lamps.map { lamp in
            // まだ落ちてきていない家具の灯りは点けない
            (lamp.light.position(relativeTo: space), lamp.light.isEnabledInHierarchy ? lamp.intensity : 0, lamp.shade == nil ? nil : lamp.color)
        }) : []
        for (i, source) in sources.enumerated() {
            var next = i < spots.count ? spots[i] : nil
            next?.intensity *= level
            if let next { source.position = next.position }
            // 設定し直すと描画の準備がやり直しになるので、位置が動いただけなら触らない
            guard isRelit(shown[i], next) else { continue }
            shown[i] = next
            if let next, next.intensity > 1 {
                source.components.set(PointLightComponent(color: RGB(next.color).uiColor, intensity: next.intensity, attenuationRadius: next.radius))
            } else {
                source.components.remove(PointLightComponent.self)
            }
        }
    }

    private func isRelit(_ old: Spot?, _ new: Spot?) -> Bool {
        guard let old, let new else { return (old == nil) != (new == nil) }
        return old.color != new.color || old.radius != new.radius || abs(old.intensity - new.intensity) > max(old.intensity, new.intensity) * 0.002
    }

    /// 照らす場所を決める。`color` が無いのは、器具の見えない天井の灯り。近くどうしは1つにまとめ、
    /// 壁に丸い跡が出ないよう高い所から広く照らす
    static func spots(_ lamps: [(position: SIMD3<Float>, intensity: Float, color: RGB?)]) -> [Spot] {
        let lamps = lamps.filter { $0.intensity > 0 }
        var spots = lamps.compactMap { lamp in lamp.color.map { Spot(position: lamp.position, color: $0.v, intensity: lamp.intensity * 2.6, radius: 4.5) } }
        var ceiling: [(center: SIMD3<Float>, intensity: Float, count: Int)] = []
        // 区画の並びは起動のたびに変わるので、置いてある順にそろえてからまとめる
        for lamp in lamps.filter({ $0.color == nil }).sorted(by: { ($0.position.z, $0.position.x) < ($1.position.z, $1.position.x) }) {
            if let i = ceiling.firstIndex(where: { simd_distance($0.center, lamp.position) < 3 }) {
                let count = Float(ceiling[i].count)
                ceiling[i].center = (ceiling[i].center * count + lamp.position) / (count + 1)
                ceiling[i].intensity = max(ceiling[i].intensity, lamp.intensity)
                ceiling[i].count += 1
            } else {
                ceiling.append((lamp.position, lamp.intensity, 1))
            }
        }
        spots += ceiling.map { light in
            Spot(position: [light.center.x, 2.15, light.center.z], color: RGB(0xFFC98C).v, intensity: light.intensity * (light.count > 1 ? 2.4 : 1.6), radius: light.count > 1 ? 6.5 : 5)
        }
        // 同じ明るさなら、もとの順を保つ
        return Array(spots.enumerated().sorted { ($0.element.intensity, -$0.offset) > ($1.element.intensity, -$1.offset) }.map(\.element).prefix(limit))
    }
}
