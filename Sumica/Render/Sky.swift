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
    /// 0 = 昼の環境光、1 = 夜の環境光
    var night: Float
    /// 室内灯の点き具合
    var lamp: Float

    var sunDirection: SIMD3<Float> {
        SIMD3(sin(azimuth) * cos(elevation), sin(elevation), cos(azimuth) * cos(elevation))
    }

    private struct Key {
        let hour: Double
        let sky: Sky
        init(_ hour: Double, _ top: UInt32, _ bottom: UInt32, _ sun: UInt32, _ intensity: Float,
             az: Float, el: Float, ambient: Float, night: Float, lamp: Float) {
            self.hour = hour
            sky = Sky(top: RGB(top), bottom: RGB(bottom), sunColor: RGB(sun), sunIntensity: intensity,
                      azimuth: az * .pi / 180, elevation: el * .pi / 180,
                      ambient: ambient, night: night, lamp: lamp)
        }
    }

    // 太陽と月の入れ替わりは、光の強さが 0 の間に済ませる
    private static let keys: [Key] = [
        Key(0.0, 0x0F1636, 0x323B70, 0xC9D4FF, 1100, az: 48, el: 48, ambient: -0.35, night: 1, lamp: 1),
        Key(4.4, 0x1B2350, 0x5A5B8E, 0xC9D4FF, 600, az: 48, el: 40, ambient: -0.35, night: 1, lamp: 1),
        Key(5.0, 0x33407A, 0xA98BA8, 0xFFB98A, 0, az: 48, el: 30, ambient: -0.6, night: 0.7, lamp: 0.6),
        Key(5.1, 0x35437D, 0xB08FA8, 0xFFB98A, 0, az: 84, el: 12, ambient: -0.6, night: 0.7, lamp: 0.6),
        Key(6.5, 0x86B2DA, 0xFFD6B0, 0xFFC08A, 2450, az: 74, el: 20, ambient: -0.35, night: 0.1, lamp: 0),
        Key(8.5, 0x9ECDE8, 0xFDECD2, 0xFFE2BC, 3200, az: 56, el: 36, ambient: -0.22, night: 0, lamp: 0),
        Key(12.0, 0x93CBEA, 0xEBF6F3, 0xFFF5E6, 3500, az: 22, el: 58, ambient: -0.18, night: 0, lamp: 0),
        Key(15.0, 0x9CCBE2, 0xFDEBCB, 0xFFE4B8, 3300, az: -38, el: 42, ambient: -0.22, night: 0, lamp: 0),
        Key(17.2, 0x7286C2, 0xFFA873, 0xFF9B55, 3500, az: -72, el: 20, ambient: -0.35, night: 0.15, lamp: 0.3),
        Key(18.4, 0x3A4080, 0xDC7C86, 0xFF7F50, 0, az: -84, el: 10, ambient: -0.5, night: 0.6, lamp: 0.9),
        Key(18.5, 0x373D7C, 0xD27785, 0x9DB3FF, 0, az: 48, el: 34, ambient: -0.5, night: 0.6, lamp: 0.9),
        Key(20.0, 0x151C46, 0x434A88, 0xC9D4FF, 1000, az: 48, el: 44, ambient: -0.35, night: 1, lamp: 1),
        Key(24.0, 0x0F1636, 0x323B70, 0xC9D4FF, 1100, az: 48, el: 48, ambient: -0.35, night: 1, lamp: 1),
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
            ambient: mix(ambient, o.ambient), night: mix(night, o.night), lamp: mix(lamp, o.lamp)
        )
    }

    /// 部屋がくすむと空も冷える
    func dulled(_ amount: Float) -> Sky {
        var sky = self
        // 夜は元が暗いので、灰色に寄せすぎない
        let grey = amount * (1 - night * 0.55)
        sky.top = top.desaturated(grey * 0.8).mixed(Palette.dirty, grey * 0.35)
        sky.bottom = bottom.desaturated(grey * 0.8).mixed(Palette.dirty, grey * 0.45)
        return sky
    }
}
