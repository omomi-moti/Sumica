import SwiftUI

/// 大きなボタンの文字。ふだんは1行に収め、文字が大きいときは縮めずに折り返す
private struct ButtonFace: ViewModifier {
    @Environment(\.dynamicTypeSize) private var typeSize

    func body(content: Content) -> some View {
        let isLarge = typeSize.isAccessibilitySize
        content
            .font(.ui(17))
            .lineLimit(isLarge ? nil : 1)
            .minimumScaleFactor(isLarge ? 1 : 0.7)
            .multilineTextAlignment(.center)
            .padding(.horizontal, isLarge ? 18 : 10)
            .padding(.vertical, isLarge ? 10 : 0)
            .frame(maxWidth: .infinity, minHeight: 54)
    }
}

private extension Shape where Self == RoundedRectangle {
    /// 1行ならカプセル、折り返したら角丸の四角になる
    static var button: RoundedRectangle { .rect(cornerRadius: 38) }
}

/// 主役の操作
struct WarmButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .modifier(ButtonFace())
            .foregroundStyle(Palette.ink.color)
            .background(Palette.warmth.color.gradient, in: .button)
            .contentShape(.button)
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(.spring(duration: 0.25, bounce: 0.4), value: configuration.isPressed)
    }
}

/// 空の上に直接置くボタン
struct GlassButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .modifier(ButtonFace())
            .foregroundStyle(.primary)
            .contentShape(.button)
            .glassEffect(.regular.interactive(), in: .button)
    }
}

/// カードの中の、主役と並ぶもう1つの選択肢。ガラスを重ねず塗りで分ける
struct SoftButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .modifier(ButtonFace())
            .foregroundStyle(.primary)
            .background(Color.softFill, in: .button)
            .contentShape(.button)
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(.spring(duration: 0.25, bounce: 0.4), value: configuration.isPressed)
    }
}

/// カードの中の控えめな操作
struct QuietButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.ui(14))
            .foregroundStyle(.primary.opacity(0.7))
            .multilineTextAlignment(.leading)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.5 : 1)
    }
}

struct RoundGlassButton: View {
    let symbol: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .medium))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 48, height: 48)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .circle)
        .accessibilityLabel(label)
        // 絵の大きさは変えない。文字を大きくしている人には、長押しで大きく見せる
        .accessibilityShowsLargeContentViewer { Label(label, systemImage: symbol) }
    }
}

/// 時間を進めたまま見ているとき、いつの様子かを伝える
struct ReturnToNowButton: View {
    let viewing: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label("\(viewing)・\(Copy.returnToNow)", systemImage: "arrow.uturn.backward")
                .font(.ui(13))
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .frame(minHeight: 44)
                .contentShape(.rect(cornerRadius: 22))
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 22))
        .padding(.top, 4)
    }
}

extension EnvironmentValues {
    /// 空の明るさに合わせた文字色
    @Entry var ink: Color = Palette.ink.color
    /// 横に広い画面で、カードを置く右側の幅。0 なら下に置く
    @Entry var sidePanel: CGFloat = 0
}

/// iPad を横にしたときは、部屋を隠さないようカードを右側に置く
enum SidePanel {
    static func width(in size: CGSize) -> CGFloat { size.width > size.height && size.width >= 900 ? 408 : 0 }
}

private struct BesideRoom: ViewModifier {
    @Environment(\.sidePanel) private var width

    func body(content: Content) -> some View {
        // 左右の余白（14pt ずつ）は、置く側で付ける
        content
            .frame(maxWidth: width > 0 ? width - 28 : nil)
            .frame(maxWidth: .infinity, alignment: width > 0 ? .trailing : .center)
    }
}

extension Color {
    /// 押せる物の地。`Color` で書く。`.primary` のままだとガラスの上で沈んで見えなくなる
    static let softFill = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 1, alpha: 0.18) : UIColor(white: 0, alpha: 0.11) })

    /// シートの小さな説明文。標準の `.secondary` は白い地で約 3.4:1 しかなく、小さい字では読みにくい
    static let note = Color(uiColor: UIColor {
        let alpha = $0.accessibilityContrast == .high ? 0.85 : 0.65
        return UIColor(white: $0.userInterfaceStyle == .dark ? 1 : 0, alpha: alpha)
    })
}

extension View {
    /// 画面の下段に置くカード。画面に収まらないときは中身が縦に流れる。
    /// 置く側で `layoutPriority(1)` を付け、空いた高さを先に渡す
    func cardSurface() -> some View {
        let card = padding(20).frame(maxWidth: .infinity, alignment: .leading)
        return ViewThatFits(in: .vertical) {
            card
            ScrollView { card }.scrollIndicatorsFlash(onAppear: true)
        }
        .frame(maxWidth: 480)
        .clipShape(.rect(cornerRadius: 34))
        .glassEffect(.regular, in: .rect(cornerRadius: 34))
    }

    /// 下段のカードなどを、横に広い画面では部屋の右側に置く
    func besideRoom() -> some View { modifier(BesideRoom()) }

    /// 3D の部屋に重ねる文字。大きい文字や、部屋に寄っているとき（`isClose`）は家具にかぶるので、ガラスを敷いて読めるようにする
    func sceneCaption(isClose: Bool = false) -> some View { modifier(SceneCaption(isClose: isClose)) }

    /// 色の付いた面や空の上に直接置く小さな文字。どの色の上でも読めるよう、濃い地を敷く
    func tagSurface() -> some View {
        foregroundStyle(.white)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Palette.ink.color.opacity(0.78), in: .rect(cornerRadius: 9))
    }
}

private struct SceneCaption: ViewModifier {
    let isClose: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    func body(content: Content) -> some View {
        if isClose || typeSize.isAccessibilitySize {
            content
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .glassEffect(.regular, in: .rect(cornerRadius: 24))
        } else {
            content
        }
    }
}

/// 同じ重みのボタンの並び。文字が大きいときは縦に積む
struct ButtonRow<Content: View>: View {
    var spacing: CGFloat = 10
    @ViewBuilder let content: Content
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: spacing)) : AnyLayout(HStackLayout(spacing: spacing))
        layout { content }
    }
}

/// 両端に分けて置く2つ。文字が大きいときは左にそろえて縦に積む
struct EdgeRow<Leading: View, Trailing: View>: View {
    var alignment: VerticalAlignment = .center
    @ViewBuilder let leading: Leading
    @ViewBuilder let trailing: Trailing
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 4) {
                leading
                trailing
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            HStack(alignment: alignment) {
                leading
                Spacer(minLength: 8)
                trailing
            }
        }
    }
}

struct ProgressLine: View {
    let value: Double

    var body: some View {
        Capsule()
            .fill(.primary.opacity(0.12))
            .frame(height: 6)
            .overlay(alignment: .leading) {
                GeometryReader { proxy in
                    Capsule().fill(Palette.warmth.color).frame(width: max(6, proxy.size.width * value))
                }
            }
            .accessibilityHidden(true)
    }
}

/// 3D の区画の上に重ねる名前。区画からはみ出さない大きさで止める
struct AreaLabels<Label: View>: View {
    let hud: StageHUD
    let kinds: [AreaKind]
    @ViewBuilder let label: (AreaKind) -> Label

    var body: some View {
        GeometryReader { _ in
            ForEach(kinds, id: \.self) { kind in
                if let point = hud.anchors[kind] { label(kind).fixedSize().position(point) }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
