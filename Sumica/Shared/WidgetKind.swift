import Foundation

/// ウィジェットの種類と、タップしたときに開く先
enum WidgetKind: String {
    case pickup, room

    init?(url: URL) {
        guard url.scheme == "sumica", let kind = url.host().flatMap(WidgetKind.init) else { return nil }
        self = kind
    }

    /// ウィジェットのタップは必ずこのアプリに届くので、ほかのアプリに向けた URL スキームの登録は要らない
    var url: URL { URL(string: "sumica://\(rawValue)")! }
}
