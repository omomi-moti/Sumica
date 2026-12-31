import Foundation
//運用しながら調整する値
enum Tuning {
    //表示上のクランプ。見た目に使う側でのみ適用する
    static let dirtinessDisplayCap = 0.6
    //通知が飛ぶ汚れ度
    static let notificationThreshold = 0.5
    //掃除の日を決めていない場所を聞く通知を、何通まで予約するか
    static let notificationDays = 3
    //ペースの既定値。設定の3択は 0.7 / 1.0 / 1.5
    static let defaultPaceMultiplier = 1.0
    //汚れ度が 0.5 に達するまでの時間。通知が飛ぶまでの日数と一致する
    static func halfLife(for kind: AreaKind) -> TimeInterval {
        switch kind {
        case .desk: 1.5 * 86_400
        case .floor: 3.5 * 86_400
        case .bed: 6.0 * 86_400
        case .kitchen: 2.0 * 86_400
        case .bath: 3.5 * 86_400
        case .toilet: 3.5 * 86_400
        }
    }
    //端末が熱いときに、3D を描く細かさを何倍に下げるか。3倍の画面なら2倍になる
    static let hotRenderRatio = 2.0 / 3
    //下げるときの下限。2倍の画面を3分の2にすると、ぼけが目立つ
    static let minimumRenderScale = 1.5
    //掃除中に、画面の部屋がすっかり綺麗になるまでの時間
    static func cleaningDuration(for kind: AreaKind) -> TimeInterval {
        switch kind {
        case .desk, .bed, .toilet: 2 * 60
        case .floor, .kitchen: 3 * 60
        case .bath: 4 * 60
        }
    }
}
