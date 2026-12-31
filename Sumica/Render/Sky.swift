import simd

/// 時刻から決まる空と光
struct Sky: Equatable {
    var top: RGB
    var bottom: RGB
    var sunColor: RGB
    var sunIntensity: Float
    /// ラジアン。南（+z）を 0 とし、東（+x）が正
    var azimuth: Float
    var elevation: Float
    /// 環境光の強さ（2 の指数）
    var ambient: Float
    /// 0 = 昼、1 = 夜。星と、くすみ方に使う
    var night: Float
    /// 室内灯の点き具合
    var lamp: Float
    /// 部屋の背後にひろがる光の色
    var halo: RGB
    /// 環境光に使う絵の目盛り。0 朝・1 昼・2 夕・3 夜で、4 で一周する
    var phase: Float

    /// 部屋の背後の光の強さ
    var haloStrength: Float { 0.72 - 0.17 * night }
    /// 台座の下に落ちる影の濃さ
    var groundShade: Float { 0.52 + 0.18 * night }

    var sunDirection: SIMD3<Float> {
        SIMD3(sin(azimuth) * cos(elevation), sin(elevation), cos(azimuth) * cos(elevation))
    }

    private struct Key {
        let hour: Double
        let sky: Sky
        init(_ hour: Double, _ top: UInt32, _ bottom: UInt32, halo: UInt32, sun: UInt32, _ intensity: Float,
             az: Float, el: Float, ambient: Float, night: Float, lamp: Float, phase: Float) {
            self.hour = hour
            sky = Sky(top: RGB(top), bottom: RGB(bottom), sunColor: RGB(sun), sunIntensity: intensity,
                      azimuth: az * .pi / 180, elevation: el * .pi / 180,
                      ambient: ambient, night: night, lamp: lamp, halo: RGB(halo), phase: phase)
        }
    }

    // 太陽と月の入れ替わりは、光の強さが 0 の間に済ませる。
    // 環境光は弱めにして、日なたと影の差を残す。上げると、どこも同じ明るさの平らな部屋になる
    private static let keys: [Key] = [
        Key(0.0, 0x0C1230, 0x232C5E, halo: 0x4A548F, sun: 0xA9BEFF, 620, az: 48, el: 48, ambient: -1.55, night: 1, lamp: 1, phase: 3),
        Key(4.4, 0x171E48, 0x4B4C80, halo: 0x6F6C9C, sun: 0xA9BEFF, 380, az: 48, el: 40, ambient: -1.45, night: 1, lamp: 1, phase: 3),
        Key(5.0, 0x2F3B75, 0x9C82A4, halo: 0xC79DA6, sun: 0xFFB98A, 0, az: 48, el: 30, ambient: -1.35, night: 0.7, lamp: 0.6, phase: 3.3),
        Key(5.1, 0x313E78, 0xA386A4, halo: 0xCDA2A6, sun: 0xFFB98A, 0, az: 84, el: 12, ambient: -1.35, night: 0.7, lamp: 0.6, phase: 3.35),
        Key(6.5, 0x82AAD4, 0xF6C9A6, halo: 0xFFE0BE, sun: 0xFFBC84, 2700, az: 74, el: 20, ambient: -1.10, night: 0.1, lamp: 0, phase: 4),
        Key(7.5, 0x9FC4DE, 0xF3D3B4, halo: 0xFFEBD0, sun: 0xFFC894, 3300, az: 65, el: 28, ambient: -1.02, night: 0.05, lamp: 0, phase: 4.1),
        Key(9.5, 0x96C6E2, 0xF0E3CA, halo: 0xFFF5E2, sun: 0xFFE6C6, 3300, az: 46, el: 42, ambient: -0.96, night: 0, lamp: 0, phase: 4.7),
        Key(12.0, 0x8CC4E4, 0xCFE6EA, halo: 0xF6FBFA, sun: 0xFFF1DC, 3250, az: 22, el: 58, ambient: -0.92, night: 0, lamp: 0, phase: 5),
        Key(15.0, 0x92C2DE, 0xEBDFC8, halo: 0xFFF2D8, sun: 0xFFE0B4, 3200, az: -38, el: 42, ambient: -0.55, night: 0, lamp: 0, phase: 5.15),
        Key(17.2, 0x6E6FB4, 0xE58F78, halo: 0xFFC79A, sun: 0xFF9A58, 5200, az: -72, el: 20, ambient: -1.05, night: 0.15, lamp: 0.36, phase: 6),
        Key(18.4, 0x353A78, 0xBF6A80, halo: 0xDD8F8C, sun: 0xFF7F50, 0, az: -84, el: 10, ambient: -1.25, night: 0.6, lamp: 0.9, phase: 6.4),
        Key(18.5, 0x323774, 0xB5667F, halo: 0xD58A8C, sun: 0x9DB3FF, 0, az: 48, el: 34, ambient: -1.27, night: 0.6, lamp: 0.9, phase: 6.45),
        Key(20.0, 0x111840, 0x2E376F, halo: 0x545E98, sun: 0xA9BEFF, 580, az: 48, el: 44, ambient: -1.50, night: 1, lamp: 1, phase: 7),
        Key(24.0, 0x0C1230, 0x232C5E, halo: 0x4A548F, sun: 0xA9BEFF, 620, az: 48, el: 48, ambient: -1.55, night: 1, lamp: 1, phase: 7),
    ]

    static func at(hour: Double) -> Sky {
        let h = min(max(hour, 0), 24)
        guard let index = keys.lastIndex(where: { $0.hour <= h }), index + 1 < keys.count else {
            return keys[keys.count - 1].sky
        }
        let a = keys[index], b = keys[index + 1]
        return a.sky.mixed(b.sky, Float((h - a.hour) / (b.hour - a.hour)))
    }

    func mixed(_ o: Sky, _ t: Float) -> Sky {
        func mix(_ a: Float, _ b: Float) -> Float { a + (b - a) * t }
        return Sky(
            top: top.mixed(o.top, t), bottom: bottom.mixed(o.bottom, t),
            sunColor: sunColor.mixed(o.sunColor, t), sunIntensity: mix(sunIntensity, o.sunIntensity),
            azimuth: mix(azimuth, o.azimuth), elevation: mix(elevation, o.elevation),
            ambient: mix(ambient, o.ambient), night: mix(night, o.night), lamp: mix(lamp, o.lamp), halo: halo.mixed(o.halo, t),
            // 近いほうへ回る。日付をまたいでも、昼を通らない
            phase: phase + (o.phase - phase).remainder(dividingBy: 4) * t
        )
    }

    /// 部屋がくすむと空も冷える
    func dulled(_ amount: Float) -> Sky {
        var sky = self
        // 夜は元が暗いので、灰色に寄せすぎない
        let grey = amount * (1 - night * 0.55)
        sky.top = top.desaturated(grey * 0.8).mixed(Palette.dirty, grey * 0.35)
        sky.bottom = bottom.desaturated(grey * 0.8).mixed(Palette.dirty, grey * 0.45)
        sky.halo = halo.desaturated(grey * 0.8).mixed(Palette.dirty, grey * 0.4)
        return sky
    }
}
