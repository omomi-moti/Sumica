import SwiftUI
import UIKit
import simd

/// sRGB の色。3D のマテリアルと SwiftUI の両方で使う
struct RGB: Equatable {
    var v: SIMD3<Float>

    init(_ v: SIMD3<Float>) { self.v = v }

    init(_ hex: UInt32) {
        v = SIMD3(Float((hex >> 16) & 0xff), Float((hex >> 8) & 0xff), Float(hex & 0xff)) / 255
    }

    func mixed(_ other: RGB, _ t: Float) -> RGB { RGB(simd_mix(v, other.v, SIMD3(repeating: t))) }

    var luminance: Float { simd_dot(v, SIMD3(0.2126, 0.7152, 0.0722)) }

    /// WCAG の相対輝度。コントラスト比はこちらで計算する
    private var relativeLuminance: Float {
        func linear(_ x: Float) -> Float { x <= 0.04045 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4) }
        return simd_dot(SIMD3(linear(v.x), linear(v.y), linear(v.z)), SIMD3(0.2126, 0.7152, 0.0722))
    }

    func contrast(with other: RGB) -> Float {
        let a = relativeLuminance, b = other.relativeLuminance
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    /// この色の上に置く文字の色。4.5:1 に届く最初のものを選ぶ。
    /// 夕方の空やトマト色のような中間の明るさでは濃紺でも足りず、黒まで下げると必ず届く
    var label: RGB { [Palette.pureWhite, Palette.ink].first { contrast(with: $0) >= 4.5 } ?? Palette.pureBlack }
    var labelColor: Color { label.color }

    func desaturated(_ amount: Float) -> RGB { mixed(RGB(SIMD3(repeating: luminance)), amount) }

    var uiColor: UIColor {
        UIColor(red: CGFloat(v.x), green: CGFloat(v.y), blue: CGFloat(v.z), alpha: 1)
    }

    var color: Color { Color(.sRGB, red: Double(v.x), green: Double(v.y), blue: Double(v.z)) }
}

enum Palette {
    // spec §4.2 の2色。澄んだ部屋は暖かく、くすんだ部屋は冷たい
    static let clean = RGB(0xF5F2EB)
    static let dirty = RGB(0x8C8C91)

    static let plaster = RGB(0xF3EEE3)
    static let slab = RGB(0xFBF8F1)
    static let oak = RGB(0xDDB488)
    static let walnut = RGB(0x9C6B45)
    static let white = RGB(0xFAF8F4)
    static let ink = RGB(0x24313B)
    static let pureWhite = RGB(0xFFFFFF)
    static let pureBlack = RGB(0x000000)
    static let steel = RGB(0xB9C0C4)

    static let tomato = RGB(0xE4573D)
    static let marigold = RGB(0xF6BE4F)
    static let teal = RGB(0x2F7F79)
    static let denim = RGB(0x6E93BC)
    static let blush = RGB(0xF0B7A8)
    static let leaf = RGB(0x4E8F5C)
    static let moss = RGB(0x2F6B4B)

    static let bathTile = RGB(0xCFE6E3)
    static let toiletFloor = RGB(0xF0D2C4)
    static let stone = RGB(0xC9C3B8)

    /// 掃除した瞬間に戻ってくる「温度」。操作の主役の色にも使う
    static let warmth = RGB(0xFFC45C)

    /// シートの文字に使う色。明るい地でも暗い地でも 4.5:1 を保つよう、外観で入れ替える
    static let alert = adaptive(light: 0xC23B22, dark: 0xFF8A70)
    static let link = adaptive(light: 0x2F7F79, dark: 0x7CC4C4)

    private static func adaptive(light: UInt32, dark: UInt32) -> Color {
        let light = RGB(light).uiColor, dark = RGB(dark).uiColor
        return Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? dark : light })
    }

    /// 図面モードのタイル
    static func tile(for kind: AreaKind) -> RGB {
        switch kind {
        case .desk: tomato
        case .floor: teal
        case .bed: denim
        case .kitchen: blush
        case .bath: RGB(0x7CC4C4)
        case .toilet: marigold
        }
    }
}

extension Font {
    /// 画面の文字。大きさに合う標準の文字スタイルへ置き換え、本人の文字サイズ設定に従う。
    /// 見出しは太く、説明は細めにして、読む順番をつける
    static func ui(_ size: CGFloat) -> Font {
        switch size {
        case 24...: .title2.weight(.bold)
        case 20..<24: .title3.weight(.bold)
        case 18..<20: .headline
        case 16..<18: .body.weight(.semibold)
        case 15..<16: .subheadline.weight(.medium)
        case 13..<15: .footnote.weight(.medium)
        case 12..<13: .caption.weight(.medium)
        default: .caption2.weight(.medium)
        }
    }
}

// MARK: - イージング

enum Ease {
    static func clamp(_ x: Float) -> Float { min(max(x, 0), 1) }

    static func smooth(_ a: Float, _ b: Float, _ x: Float) -> Float {
        let t = clamp((x - a) / (b - a))
        return t * t * (3 - 2 * t)
    }

    static func outCubic(_ t: Float) -> Float { 1 - pow(1 - clamp(t), 3) }
    static func inOut(_ t: Float) -> Float { smooth(0, 1, t) }

    /// 少し行き過ぎて戻る
    static func outBack(_ t: Float, _ overshoot: Float = 1.9) -> Float {
        let x = clamp(t) - 1
        return 1 + (overshoot + 1) * x * x * x + overshoot * x * x
    }

    /// 落ちて小さく弾む
    static func outBounce(_ t: Float) -> Float {
        let n: Float = 7.5625, d: Float = 2.75
        var x = clamp(t)
        if x < 1 / d { return n * x * x }
        if x < 2 / d { x -= 1.5 / d; return n * x * x + 0.75 }
        if x < 2.5 / d { x -= 2.25 / d; return n * x * x + 0.9375 }
        x -= 2.625 / d
        return n * x * x + 0.984375
    }
}
