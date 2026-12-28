import Foundation
//区画の種類
enum AreaKind: String, CaseIterable, Codable, CodingKeyRepresentable {
    case desk
    case floor
    case bed
    case kitchen
    case bath
    case toilet

    var displayName: String {
        switch self {
        case .desk: "机まわり"
        case .floor: "床"
        case .bed: "ベッドまわり"
        case .kitchen: "キッチン"
        case .bath: "お風呂"
        case .toilet: "トイレ"
        }
    }

    /// 水回り。間仕切りで囲む
    var isWet: Bool { self == .bath || self == .toilet }
}
