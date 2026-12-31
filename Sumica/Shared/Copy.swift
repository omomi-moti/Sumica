import Foundation

/// 画面と通知に出る言葉は、すべてここに置く。家具の名前だけは `FurnitureKind` にある。
///
/// - 見出しと返事は、急がせず、ゆっくり語りかける。「大丈夫です」「終わりました」と言い切って閉じない（spec §5.3）
/// - ボタンと項目の名前は短く、押すと起きることをそのまま書く。困ったときの知らせは、はっきり書く
/// - アプリの中の部屋は「おへや」、本物の部屋は「部屋」。語りかける文では「お掃除」、ボタンと項目の名前では「掃除」
/// - 「だいたい」「様子」「〜の分」のような、何のことか決まらない言葉で済ませない
/// - 「ぴかぴか」「すっきり」のような大げさな言葉で盛らない。「きれい」「片付いた」で足りる
/// - 1文なら「。」を付けず、2文以上なら付ける。問いかけには「？」を付ける
/// - 見出しの1行は12文字まで。超えるときは、意味の切れ目に改行を入れる
/// - 主語はおへやに置き、日が空いたことを責めない
enum Copy {

    // MARK: - ホーム

    static func greeting(hour: Double) -> String {
        switch hour {
        case 4..<11: "おはようございます"
        case 11..<17: "こんにちは"
        case 17..<23: "おかえりなさい"
        default: "こんばんは"
        }
    }

    static func headline(hour: Double, average: Double, worst: AreaKind?, isAnswered: Bool, isLeft: Bool, promise: CleaningPromise?, isRestDay: Bool, isAway: Bool) -> String {
        if isAway { return "おへやは、そのまま\n待っていますよ" }
        if let promise { return "\(promise.kind.displayName)のお掃除は、\n\(clock(promise.cue.time))からですね" }
        if isRestDay { return "今日は、\nお掃除もお休みですね" }
        if average < 0.12 { return "おへやが、きれいですね" }
        if isAnswered { return isLeft ? calm(hour: hour) : "今日はゆっくりしましょう" }
        if average < 0.30 { return "今日も、\n居心地のいいおへやですね" }
        guard average < 0.50, let worst else { return "1か所だけ、\nお掃除しませんか？" }
        return "\(worst.displayName)が、\n少し気になります"
    }

    /// 今日は掃除しないと決めたとき。掃除には触れず、くつろいだひと言にする
    private static func calm(hour: Double) -> String {
        switch hour {
        case 4..<11: "ゆっくり始まる、\nいい朝ですね"
        case 11..<17: "のんびりした、\nいい一日ですね"
        case 17..<19: "おだやかな、\nいい夕方ですね"
        case 19..<23: "今日は、落ち着いた\nいい夜ですね"
        default: "静かな、いい夜ですね"
        }
    }

    static let resting = "気になる場所があれば、タップしてみてください"
    static let settings = "設定"
    static let timeTravel = "時間を進める"
    static let remodel = "模様替え"
    static let showPlan = "平面図で見る"
    static let showSolid = "立体で見る"
    static let returnToNow = "今に戻る"

    // MARK: - 記録の読み書き

    static let openFailed = "記録を開けませんでした"
    static let openFailedNote = "記録は消さずに残してあります。端末の空き容量を確かめて、もう一度開いてください。"
    static let openAgain = "もう一度開く"
    static let saveFailed = "記録を保存できませんでした"
    static let saveFailedNote = "このまま閉じると、今の変更が消えます。端末の空き容量を確かめて、もう一度保存してください。"
    static let saveAgain = "もう一度保存する"

    // MARK: - 今日の問い

    static func question(for kind: AreaKind) -> String { "\(kind.displayName)は片付いていますか？" }
    static func scheduledQuestion(for kind: AreaKind) -> String { "今日は\(kind.displayName)のお掃除の日ですね。\n片付いていますか？" }
    static let isTidy = "片付いている"
    static let isNotTidy = "まだ"
    static func confirmed(_ kind: AreaKind) -> String { "\(kind.displayName)は、きれいですね" }

    static let suggestion = "まずはこれだけ"
    static let another = "ほかの案を見る"
    static let startCleaning = "掃除を始める"
    static let later = "あとでやる"
    static let notToday = "今日はやらない"
    static let skippedToday = "今日は、のんびりいきましょう"

    static func microTasks(for kind: AreaKind) -> [String] {
        switch kind {
        case .desk: ["コップを1つ片付ける", "いらない紙を1枚捨てる", "ペンを元の場所に戻す", "充電ケーブルをまとめる"]
        case .floor: ["床の服を1枚拾う", "カバンを元の場所に戻す", "ごみ袋を取り替える", "床をひと拭きする"]
        case .bed: ["枕の位置を直す", "枕元の物を1つ片付ける", "布団をめくって風を通す"]
        case .kitchen: ["コップを1つ洗う", "コンロをひと拭きする", "排水口のごみを捨てる"]
        case .bath: ["ボトルの底を洗い流す", "鏡をひと拭きする", "排水口の髪の毛を取る"]
        case .toilet: ["ペーパーを補充する", "便座をひと拭きする", "床をひと拭きする"]
        }
    }

    /// 燃えるごみの日の前の日だけ、最初に出す案
    static let bagOneThing = "ごみを1つ、明日出す袋に入れる"

    // MARK: - あとでやる

    static let laterTitle = "いつにしましょうか？"
    static let laterNote = "選んだ時刻に、1回だけお知らせします"
    static let laterDeniedNote = "通知が切れているので、アプリを開いたときにお知らせします"

    static func cue(_ cue: CleaningPromise.Cue) -> String {
        switch cue {
        case .lunch: "お昼を食べたら"
        case .home: "家に帰ったら"
        case .bath: "お風呂の前に"
        case .sleep: "寝る前に"
        }
    }

    static func promised(_ cue: CleaningPromise.Cue) -> String { "では、また\(clock(cue.time))に" }
    static func promiseLabel(_ promise: CleaningPromise) -> String { "\(self.cue(promise.cue))、お掃除の予定です" }
    static let promisedWithoutNotice = "通知は届きませんが、アプリを開いたときにお知らせします"
    static let startNow = "今やる"
    static let cancelPromise = "予定をやめる"
    static let promiseCanceled = "では、また今度にしましょう"

    // MARK: - 区画に寄ったとき

    static func lastCleaned(_ elapsed: String) -> String { "最後のお掃除は、\(elapsed)" }
    static let wipeHint = "お掃除が済んでいたら、指でこすると、おへやもきれいになります"
    static let alreadyClean = "ここは、きれいですね"
    static let markClean = "掃除済みにする"
    static let alreadyDirty = "もう汚れている"
    static func markedDirty(_ kind: AreaKind) -> String { "おへやの\(kind.displayName)にも、汚れを足しました" }
    static let back = "戻る"
    static func wiped(_ kind: AreaKind) -> String { "\(kind.displayName)が、きれいになりましたね" }

    // MARK: - 猫のそばにいるとき

    static let petTitle = "なでてみてください"
    static let petHint = "なで続けると、おなかを見せてくれます"
    static let playTitle = "指で動かしてみてください"
    static let playHint = "止めて待つと、飛びついてきます"
    /// 「視差効果を減らす」がオンのとき
    static let calmPlayHint = "猫が、目で追いかけてくれます"
    static let takeOutWand = "猫じゃらしで遊ぶ"

    // MARK: - 掃除中

    static func cleaning(_ kind: AreaKind) -> String { "\(kind.displayName)をお掃除中" }
    static let cleaningNote = "スマホは置いたままで、ゆっくりどうぞ"
    static let roomIsClean = "おへやは、ひと足先にきれいになりました"
    static let finish = "終わった"
    static let quit = "途中でやめる"
    static let kept = "ここまでのお掃除を、おへやに残しました"
    static let undoRecord = "記録を取り消す"
    static let undone = "おへやを、お掃除の前に戻しました"
    static let mute = "音を消す"
    static let unmute = "音を出す"

    static func done(_ kind: AreaKind) -> String { "\(kind.displayName)が、きれいになりましたね" }
    static func doneNote(minutes: Int) -> String { minutes < 1 ? "あっという間でしたね" : "\(minutes)分、おつかれさまでした" }
    static let compare = "押している間、お掃除前が見えます"
    static let comparing = "お掃除前"
    static let close = "閉じる"

    // MARK: - 時間を進める

    static func moment(daysAhead: Int, hour: Double, isNow: Bool) -> String {
        switch daysAhead {
        case 0: isNow ? "今" : "今日の\(partOfDay(hour: hour))"
        case 1: "明日の\(partOfDay(hour: hour))"
        default: "\(daysAhead)日後の\(partOfDay(hour: hour))"
        }
    }

    static func viewing(_ moment: String) -> String { "\(moment)を表示中" }
    static let stayHere = "この日のまま見る"
    static let rulerNow = "今"
    static func rulerDay(_ day: Int) -> String { "\(day)日" }

    private static func partOfDay(hour: Double) -> String {
        switch hour {
        case 4..<6: "明け方"
        case 6..<10: "朝"
        case 10..<15: "昼"
        case 15..<17: "午後"
        case 17..<19: "夕方"
        case 19..<23: "夜"
        default: "深夜"
        }
    }

    static func elapsed(since date: Date, now: Date, calendar: Calendar = .current) -> String {
        if now.timeIntervalSince(date) < 3_600 { return "さっき" }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now)).day ?? 0
        return switch days {
        case ..<1: "今日"
        case 1: "昨日"
        default: "\(days)日前"
        }
    }

    // MARK: - はじめて使うとき

    static let chooseTitle = "お掃除したい場所を選んでください"
    static let chooseNote = "あとから変えられます"
    static let keepLast = "1か所は残してください"
    static let next = "次へ"
    static let lastCleanedTitle = "最後にお掃除したのは、いつですか？"
    static let lastCleanedNote = "思い出せる範囲で構いませんよ"

    static func lastCleaned(_ answer: LastCleaned) -> String {
        switch answer {
        case .today: "今日"
        case .fewDays: "2〜3日前"
        case .longAgo: "もっと前"
        }
    }

    static func askNotificationTitle(_ time: String) -> String { "\(time)に、お知らせしてもいいですか？" }
    static let askNotificationNote = "「机まわりは片付いていますか？」のように、1か所だけ聞きます。届くのは、1日1通までです。"
    static let allow = "通知を受け取る"
    static let notNow = "今はやめておく"

    // MARK: - 設定

    static let morningNotification = "朝の通知"
    static let morningNotificationNote = "片付いているかどうか、1日に1か所だけ聞きます"
    static let notificationTime = "通知の時刻"
    static let openSystemSettings = "設定アプリで通知を許可する"
    static let paceTitle = "汚れる速さ"
    static let paces: [(label: String, value: Double)] = [("速め", 0.7), ("ふつう", 1.0), ("ゆっくり", 1.5)]
    static func paceNote(days: String) -> String { "机まわりは、約\(days)日で汚れが目立ってきます" }
    static let musicTitle = "掃除中の曲"
    static let musicByTime = "時間に合わせる"
    static func mood(_ mood: MusicMood) -> String {
        switch mood {
        case .morning: "朝"
        case .day: "昼"
        case .evening: "夕方"
        case .night: "夜"
        }
    }
    static func musicNote(_ mood: MusicMood, isAutomatic: Bool) -> String {
        let song = switch mood {
        case .morning: "ギターと鉄琴の、軽やかな曲"
        case .day: "ピアノとマリンバの、はずむ曲"
        case .evening: "ギターとピアノのボサノバ"
        case .night: "ビブラフォンとブラシの、静かなジャズ"
        }
        return isAutomatic ? "今は\(Copy.mood(mood))。\(song)です。" : song
    }
    static let cleaningDaysRow = "掃除の曜日と通知"
    static let pickupDaysRow = "ごみの日と通知"
    static let away = "しばらく休む"
    static let awayNote = "旅行などで家を空ける間、汚れもごみも通知もお休みします"
    static let awayLastDay = "休む最後の日"
    static let startAway = "この日まで休む"
    static let changeAway = "この日までに変える"
    static let endAway = "休みを終える"
    static func awayUntil(_ until: Date) -> String { "\(date(until.addingTimeInterval(-1)))まで" }
    static func awayTitle(_ until: Date) -> String { "\(awayUntil(until))、お休み中です" }
    static let awayCardNote = "汚れとごみは、お休み前の続きから始まります"
    static let reset = "最初からやり直す"
    static let resetTitle = "最初からやり直しますか？"
    static let resetNote = "おへやの記録と間取りが消えます。元には戻せません。"
    static let resetConfirm = "消してやり直す"
    static let cancel = "キャンセル"
    static let privacyPolicy = "プライバシーポリシー"
    static let support = "サポート"

    // MARK: - 模様替え

    static let undo = "元に戻す"
    static let complete = "完了"
    static let furnitureTab = "家具"
    static let zonesTab = "間取り"
    static let catTab = "猫"
    static let furnitureHint = "家具は指で動かせます。\n床をなぞって見回せます。"
    static let selectedHint = "2本の指でひねると、向きが変わります"
    static let zonesHint = "場所を別の場所に重ねると、入れ替わります"
    static func swapHint(_ name: String) -> String { "離すと「\(name)」と入れ替わります" }
    static func swapAction(_ name: String) -> String { "\(name)と入れ替える" }
    static let zoneHint = "黄色い角を引くと、隣の場所も一緒に動きます"
    static let catHint = "好きな猫を選んでみてください。\n床をなぞって見回せます。"
    static func cat(_ kind: CatKind) -> String {
        switch kind {
        case .grayWhite: "灰白ハチワレ"
        case .white: "白"
        case .black: "黒"
        case .orange: "茶トラ"
        case .brownTabby: "キジトラ"
        case .silverTabby: "サバトラ"
        case .calico: "三毛"
        case .tortoiseshell: "サビ"
        case .tuxedo: "黒白ハチワレ"
        case .siamese: "シャム"
        }
    }
    /// 選んだ猫の性格。中身は `CatNature` にそろえる
    static func catNature(_ kind: CatKind) -> String {
        switch kind {
        case .grayWhite: "おだやかで、なでられるのが好きです"
        case .white: "用心深く、じっくりねらって飛びつきます"
        case .black: "人懐こくて、よくこちらを見ます"
        case .orange: "甘えんぼうで、すぐにおなかを見せます"
        case .brownTabby: "とても元気で、夜によく走り回ります"
        case .silverTabby: "慎重で、よくねらってから飛びつきます"
        case .calico: "気まぐれで、なかなかおなかを見せません"
        case .tortoiseshell: "落ち着いていて、夜も静かに過ごします"
        case .tuxedo: "遊び好きで、すぐに飛びつきます"
        case .siamese: "甘えんぼうで、夜は元気に走り回ります"
        }
    }
    static let rotate = "回す"
    static let putAway = "しまう"
    static let deselect = "選ぶのをやめる"
    static func tooMany(_ limit: Int) -> String { "家具を置けるのは、\(limit)個までです" }
    static func zoneRemoved(_ kind: AreaKind) -> String { "「完了」を押すと、\(kind.displayName)のお掃除の記録も消えます" }
    static let lastZone = "場所は、1つ以上残してください"
    static let noSpace = "空きがありません。場所を小さくするか、おへやを広げてください。"
    static let roomIsFull = "おへやは、これ以上狭くできません"

    // MARK: - 読み上げだけで使う言葉

    static func areaLabel(_ kind: AreaKind, elapsed: String) -> String { "\(kind.displayName)、最後のお掃除は\(elapsed)" }
    static let catLabel = "猫"
    static func instruments(_ count: Int) -> String { "楽器が\(count)つ鳴っています" }
    static func place(_ name: String) -> String { "\(name)を置く" }
    static func choose(_ name: String, from count: Int) -> String { "\(name)、\(count)種類から選ぶ" }
    static let backToCatalog = "家具の一覧に戻る"
    static let addZone = "場所を足す"
    static let removeZone = "場所を外す"
    static func preset(_ name: String) -> String { "見本、\(name)" }
    static func swatch(_ number: Int) -> String { "色\(number)" }
    static func zoneSize(_ name: String, _ width: String, _ depth: String) -> String { "\(name)、\(width)かける\(depth)メートル" }
    static func corner(_ name: String, isRight: Bool, isBottom: Bool) -> String { "\(name)の\(isRight ? "右" : "左")\(isBottom ? "下" : "上")の角" }
    static let roomWidth = "おへやの幅"
    static let roomDepth = "おへやの奥行き"
    static func meters(_ value: String) -> String { "\(value)メートル" }
    static let directions = (left: "左へ", right: "右へ", back: "奥へ", front: "手前へ")

    // MARK: - 掃除の曜日

    static let cleaningDays = "掃除の曜日"
    static let cleaningDaysNote = "選んだ曜日に、その場所のことを聞きます。決めなくても使えます。"
    static let everyDay = "毎日"
    static let noDay = "お任せ"
    /// 日曜から始まる。`Calendar` の曜日の番号と合わせる
    static let weekdays = ["日", "月", "火", "水", "木", "金", "土"]
    static func weekday(_ number: Int) -> String { weekdays[number - 1] }
    static func weekdayLabel(_ number: Int) -> String { weekday(number) + "曜日" }

    static func daysSummary(_ days: Set<Int>) -> String {
        switch days.count {
        case 0: noDay
        case 7: everyDay
        default: weekOrder.filter(days.contains).map(weekday).joined(separator: "・")
        }
    }

    /// 月曜から並べる
    static let weekOrder = [2, 3, 4, 5, 6, 7, 1]

    // MARK: - ウィジェット

    static let pickupWidget = "ごみの日"
    static let pickupWidgetNote = "次に出すごみと、あと何日かが分かります"
    static let roomWidget = "おへや"
    static let roomWidgetNote = "おへやの今の汚れ具合を、ホーム画面でのぞけます"
    static let widgetEmpty = "アプリを開くと、ここにおへやが出ます"

    static func daysLeft(_ days: Int) -> String {
        switch days {
        case ...0: "今日"
        case 1: "明日"
        default: "あと\(days)日"
        }
    }

    /// いちばん汚れている場所だけを言う。`worst` は通知で聞くほど汚れているときに渡す。
    /// 幅が狭く、1文だと言葉の途中で折れるので、場所と様子を2段に分ける
    static func roomGlance(worst: AreaKind?, average: Double, isAway: Bool) -> (place: String, state: String) {
        if isAway { return ("おへや", "待っていますよ") }
        if let worst { return (worst.displayName, "少し気になります") }
        return ("おへや", average < 0.12 ? "きれいです" : "居心地よさそうです")
    }

    // MARK: - ガレージ

    static let roomTab = "おへや"
    static let garageTab = "ガレージ"
    static let garageTabDue = "出すごみがあります"

    static func trash(_ kind: TrashKind) -> String {
        switch kind {
        case .burnable: "燃えるごみ"
        case .plastic: "プラスチック"
        case .bottles: "びん・缶・ペットボトル"
        case .paper: "古紙・段ボール"
        case .nonBurnable: "燃えないごみ"
        }
    }

    /// 文の中で使う短い名前
    static func shortTrash(_ kind: TrashKind) -> String {
        switch kind {
        case .bottles: "びん・缶"
        case .paper: "古紙"
        default: trash(kind)
        }
    }

    static func names(_ kinds: [TrashKind]) -> String {
        // 3つ以上は「と」でつなぐと長い
        kinds.count > 2 ? "\(kinds.count)種類のごみ" : kinds.map(shortTrash).joined(separator: "と")
    }
    static func date(_ date: Date) -> String {
        let parts = Calendar.current.dateComponents([.month, .day, .weekday], from: date)
        return "\(parts.month ?? 1)月\(parts.day ?? 1)日(\(weekday(parts.weekday ?? 1)))"
    }
    static func clock(_ time: ClockTime) -> String { String(format: "%d:%02d", time.hour, time.minute) }

    /// 今日・明日・曜日・日付のうち、いちばん短く伝わるもの
    static func when(_ date: Date, now: Date, calendar: Calendar = .current) -> String {
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date)).day ?? 0
        return switch days {
        case ...0: "今日"
        case 1: "明日"
        case 2...6: weekday(calendar.component(.weekday, from: date)) + "曜"
        default: "\(calendar.component(.month, from: date))/\(calendar.component(.day, from: date))"
        }
    }

    static let garageEmpty = "ごみの日を決めましょう"
    static func garageToday(_ kinds: [TrashKind]) -> String { "今日は\(names(kinds))の日です" }
    static func garageTomorrow(_ kinds: [TrashKind]) -> String { "明日は\(names(kinds))の日です" }
    static func garageNext(_ kind: TrashKind, _ when: String) -> String { "次は\(when)の\(shortTrash(kind))です" }
    static let garageTruck = "収集車が来ましたよ"

    static let setPickupTitle = "ごみの日を入れると、\n出す日までお手伝いします"
    static let setPickupNote = "お住まいの地域の収集カレンダーを見ながら決めてください"
    static let setPickup = "ごみの日を決める"
    static let changePickup = "ごみの日を変える"

    static let eveTitle = "今夜のうちに、まとめておきませんか？"
    static let eveNote = "玄関に置いておけば、朝は持って出るだけですよ"
    static let bagged = "まとめた"
    static let readyTitle = "明日の準備は、もうできていますね"
    static func readyNote(_ deadline: String) -> String { "あとは朝\(deadline)までに、家を出るついでに出しましょう" }
    static let notBaggedYet = "まだまとめていない"

    static func todayTitle(_ deadline: String) -> String { "\(deadline)までに、出しに行きましょう" }
    static func todayNote(isBagged: Bool) -> String { isBagged ? "まとめた分を、家を出るときに持っていきましょう" : "家を出るついでなら、一度で済みますよ" }
    static let takenOut = "出してきた"
    static func lateTitle(_ kinds: [TrashKind]) -> String { "\(names(kinds))は出せましたか？" }
    static func lateNote(_ next: String) -> String { "次は\(next)です" }
    static let notTaken = "今回は出さない"
    static func missedTitle(_ kinds: [TrashKind], _ date: Date) -> String { "\(self.date(date))の\(names(kinds))は出せましたか？" }
    static let notTakenOut = "出していない"
    static let askPickupTitle = "ごみの日の前の夜と当日の朝に、お知らせしてもいいですか？"
    static let askPickupNote = "夜はまとめる時間、朝は出す時間をお知らせします。時刻は変えられます。"
    static let noticeDenied = "通知が切れています。端末の設定で変えられます。"
    static let onlyOne = "1種類だけ記録するときは、そのごみをタップしてください"
    static func tookOut(_ kinds: [TrashKind]) -> String { "\(names(kinds))が、片付きましたね" }
    static func nextPickup(_ date: String) -> String { "次は\(date)です" }
    static func rareNext(_ kind: TrashKind, _ date: String) -> String { "\(shortTrash(kind))の次の回は、\(date)です" }
    static let garageQuiet = "この1週間のごみの日"
    static let today = "今日"
    static let garageNoPickup = "この1週間は、ごみの日がありません"
    static let garageHint = "ごみを出したら、タップして記録できます"
    static func skipped(_ next: String) -> String { "次は\(next)です" }

    static func fill(_ value: Double) -> String {
        switch value {
        case ..<0.25: "ほとんど空です"
        case ..<0.6: "半分くらい溜まりました"
        case ..<0.95: "もうすぐいっぱいです"
        default: "いっぱいです"
        }
    }
    static func fillLabel(_ kind: TrashKind, _ value: Double, _ when: String?) -> String {
        [trash(kind), fill(value), when.map { "次は\($0)" }].compactMap(\.self).joined(separator: "、")
    }
    static func lastTaken(_ elapsed: String) -> String { "最後に出したのは\(elapsed)" }
    static let neverTaken = "まだ出した記録がありません"
    static let alreadyFull = "もういっぱい"
    static let stillRoom = "まだ入る"
    static let corrected = "溜まる速さを直しました"
    static let notSet = "未定"

    static let pickupDays = "ごみの日"
    static let pickupDaysNote = "使う種類だけ入れてください"
    static let closures = "収集がない期間"
    static let closuresNote = "年末年始などを入れると、その間はごみの日もお休みになります。お住まいの地域の収集カレンダーを確かめてください。"
    static let newClosure = "期間を足す"
    static let addClosure = "足す"
    static let closureFirst = "最初の日"
    static let closureLast = "最後の日"
    static func closure(_ off: OffPeriod) -> String {
        let first = date(off.from), last = date(off.until.addingTimeInterval(-1))
        return first == last ? first : "\(first)〜\(last)"
    }
    static func removeClosure(_ off: OffPeriod) -> String { "\(closure(off))を消す" }
    static let everyWeek = "毎週"
    static func weeks(_ weeks: Set<Int>) -> String { weeks.isEmpty ? everyWeek : "第" + weeks.sorted().map(String.init).joined(separator: "・第") }
    static let weekChoices: [Set<Int>] = [[], [1, 3], [2, 4], [1], [2], [3], [4]]
    static let whichWeek = "何週目"
    static let deadline = "ごみを出す締め切り"
    static let eveNotification = "前の日の夜に通知"
    static let eveNotificationNote = "夜のうちにまとめておくと、朝が楽になります"
    static let pickupNotification = "当日の朝に通知"
    static let pickupNotificationNote = "家を出る少し前にすると、ついでに出せます"
    static let afterDeadline = "この時刻だと、締め切りに間に合いません"

    // MARK: - 通知

    static func notice(_ notice: NoticePlan.Notice) -> String {
        var text: String
        switch notice.message {
        case .question(let kind):
            text = question(for: kind)
        case .cleaning(let kinds):
            text = "今日は\(kinds.map(\.displayName).joined(separator: "と"))のお掃除の日です。\(microTasks(for: kinds[0])[0])だけでも、いかがですか？"
        case .eve(let kinds, let rare):
            text = "明日は\(names(kinds))の日です。今夜のうちにまとめて、玄関に置いておきませんか？"
            if let rare { text += rareNext(rare.kind, date(rare.next)) + "。" }
        case .pickup(let kinds, let isBagged, let cleaning, let rare):
            text = "今日は\(names(kinds))の日です。" + (isBagged ? "家を出るときに、まとめた分を持っていきましょう。" : "家を出る前に、まとめて持っていきませんか？")
            if let rare { text += rareNext(rare.kind, date(rare.next)) + "。" }
            if !cleaning.isEmpty { text += "\(cleaning.map(\.displayName).joined(separator: "と"))のお掃除の日でもあります。" }
        }
        if notice.isLast { text += "この先もお知らせできるように、一度おへやをのぞいてみませんか？" }
        return text
    }

    static func promiseBody(_ promise: CleaningPromise) -> String {
        "\(promise.kind.displayName)のお掃除の時間です。\(microTasks(for: promise.kind)[0])だけでも、いかがですか？"
    }
}
