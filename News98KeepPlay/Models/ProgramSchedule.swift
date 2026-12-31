import Foundation

/// 星期幾（對應台北時間）
enum ScheduleDay: Int, CaseIterable, Identifiable {
    case monday = 2
    case tuesday = 3
    case wednesday = 4
    case thursday = 5
    case friday = 6
    case saturday = 7
    case sunday = 1

    var id: Int { rawValue }

    var shortName: String {
        switch self {
        case .monday: return "週一"
        case .tuesday: return "週二"
        case .wednesday: return "週三"
        case .thursday: return "週四"
        case .friday: return "週五"
        case .saturday: return "週六"
        case .sunday: return "週日"
        }
    }

    static var orderedCases: [ScheduleDay] {
        [.monday, .tuesday, .wednesday, .thursday, .friday, .saturday, .sunday]
    }

    static func from(calendarWeekday: Int) -> ScheduleDay {
        ScheduleDay(rawValue: calendarWeekday) ?? .monday
    }
}

/// 單一時段節目資料
struct RadioProgram: Identifiable, Hashable {
    let hour: Int           // 0...23（台北時間）
    let title: String
    let host: String
    let isReplay: Bool

    var id: String { "\(hour)-\(title)" }

    var timeRangeText: String {
        let start = String(format: "%02d:00", hour)
        let end = String(format: "%02d:00", (hour + 1) == 24 ? 24 : (hour + 1))
        return "\(start) - \(end)"
    }
}

/// 九八新聞台 FM 98.1 每日 24 小時節目表（依官方節目表與台北時區 Asia/Taipei 排程）
struct News98Schedule {
    static let taipeiTimeZone = TimeZone(identifier: "Asia/Taipei") ?? TimeZone(secondsFromGMT: 8 * 3600)!

    static var taipeiCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = taipeiTimeZone
        return cal
    }

    /// 取得指定日期（台北時區）目前正在播出的節目與該小時進度（0.0...1.0）
    static func currentProgram(at date: Date = Date()) -> (day: ScheduleDay, program: RadioProgram, progress: Double) {
        let cal = taipeiCalendar
        let comps = cal.dateComponents([.weekday, .hour, .minute, .second], from: date)
        let day = ScheduleDay.from(calendarWeekday: comps.weekday ?? 2)
        let hour = comps.hour ?? 0
        let minute = comps.minute ?? 0
        let second = comps.second ?? 0

        let programs = programs(for: day)
        let matched = programs.first(where: { $0.hour == hour }) ?? RadioProgram(
            hour: hour,
            title: "九八新聞台 FM 98.1 現場直播",
            host: "News98",
            isReplay: false
        )
        let progress = Double(minute * 60 + second) / 3600.0
        return (day, matched, min(max(progress, 0.0), 1.0))
    }

    /// 取得下一個時段的節目
    static func nextProgram(at date: Date = Date()) -> RadioProgram {
        let nextDate = date.addingTimeInterval(3600)
        return currentProgram(at: nextDate).program
    }

    /// 台北時間字串（例如：週三 14:25）
    static func taipeiClockString(at date: Date = Date()) -> String {
        let cal = taipeiCalendar
        let comps = cal.dateComponents([.weekday, .hour, .minute], from: date)
        let day = ScheduleDay.from(calendarWeekday: comps.weekday ?? 2)
        let hour = comps.hour ?? 0
        let minute = comps.minute ?? 0
        return String(format: "台北時間 %@ %02d:%02d", day.shortName, hour, minute)
    }

    /// 取得某一天完整 06:00 ～ 隔日 06:00（依官方節目表排序，06:00 開播至 05:00）
    static func displayOrderedPrograms(for day: ScheduleDay) -> [RadioProgram] {
        let all = programs(for: day)
        let daytime = all.filter { $0.hour >= 6 }.sorted { $0.hour < $1.hour }
        let lateNight = all.filter { $0.hour < 6 }.sorted { $0.hour < $1.hour }
        return daytime + lateNight
    }

    static func programs(for day: ScheduleDay) -> [RadioProgram] {
        switch day {
        case .monday, .tuesday, .wednesday, .thursday, .friday:
            return weekdayPrograms(for: day)
        case .saturday:
            return saturdayPrograms
        case .sunday:
            return sundayPrograms
        }
    }

    private static func weekdayPrograms(for day: ScheduleDay) -> [RadioProgram] {
        let isFriday = (day == .friday)
        let isMonday = (day == .monday)

        let slot13Title = isFriday ? "新聞．幸福號列車" : "新聞．加油！強一點"
        let slot13Host = isFriday ? "張曼娟" : "趙自強"

        let slot20Title: String
        let slot20Host: String
        if isMonday {
            slot20Title = "全民On Call：全能狗S 寵物當家"
            slot20Host = "楊靜宇"
        } else if isFriday {
            slot20Title = "全民On Call：呂秋遠時間"
            slot20Host = "呂秋遠"
        } else {
            slot20Title = "全民On Call：名醫時間"
            slot20Host = "名醫群"
        }

        let slot22Title = isFriday ? "幸福號列車（重播）" : "加油！強一點（重播）"
        let slot22Host = isFriday ? "張曼娟" : "趙自強"

        return [
            RadioProgram(hour: 0, title: "財經起床號（重播）", host: "陳鳳馨", isReplay: true),
            RadioProgram(hour: 1, title: "世界一把抓（重播）", host: "News98 主持群", isReplay: true),
            RadioProgram(hour: 2, title: "世界一把抓（重播）", host: "News98 主持群", isReplay: true),
            RadioProgram(hour: 3, title: "菁彩12點（重播）", host: "尹乃菁", isReplay: true),
            RadioProgram(hour: 4, title: "98音樂風", host: "98DJ", isReplay: false),
            RadioProgram(hour: 5, title: "財經一路發（重播）", host: "阮慕驊", isReplay: true),
            RadioProgram(hour: 6, title: "98早報．財富江啟動", host: "李德瑜、江國中", isReplay: false),
            RadioProgram(hour: 7, title: "新聞．財經起床號", host: "陳鳳馨", isReplay: false),
            RadioProgram(hour: 8, title: "新聞．財經起床號", host: "陳鳳馨", isReplay: false),
            RadioProgram(hour: 9, title: "新聞．世界一把抓", host: "葉芷娟、楊照、陳永峰、林昌興", isReplay: false),
            RadioProgram(hour: 10, title: "新聞．世界一把抓", host: "葉芷娟、楊照、施孝瑋、楊渡、戚海倫", isReplay: false),
            RadioProgram(hour: 11, title: "新聞．名醫On Call", host: "藥理詩詩", isReplay: false),
            RadioProgram(hour: 12, title: "新聞．菁彩12點", host: "尹乃菁", isReplay: false),
            RadioProgram(hour: 13, title: slot13Title, host: slot13Host, isReplay: false),
            RadioProgram(hour: 14, title: slot13Title, host: slot13Host, isReplay: false),
            RadioProgram(hour: 15, title: "新聞．投資理財王", host: "張琦蓁、周致偉、桂花、林和彥", isReplay: false),
            RadioProgram(hour: 16, title: "新聞．股市漲先機／股市A指標", host: "洪士哲／陳彥蓉", isReplay: false),
            RadioProgram(hour: 17, title: "新聞．財經一路發", host: "阮慕驊", isReplay: false),
            RadioProgram(hour: 18, title: "新聞．財經一路發", host: "阮慕驊", isReplay: false),
            RadioProgram(hour: 19, title: "新聞．股市王牌／漲停逸族", host: "何金城／謝逸文", isReplay: false),
            RadioProgram(hour: 20, title: slot20Title, host: slot20Host, isReplay: false),
            RadioProgram(hour: 21, title: "股市期皇后", host: "莊佳螢", isReplay: false),
            RadioProgram(hour: 22, title: slot22Title, host: slot22Host, isReplay: true),
            RadioProgram(hour: 23, title: slot22Title, host: slot22Host, isReplay: true)
        ]
    }

    private static let saturdayPrograms: [RadioProgram] = [
        RadioProgram(hour: 0, title: "98音樂風", host: "小魚", isReplay: false),
        RadioProgram(hour: 1, title: "98音樂風", host: "祐堂", isReplay: false),
        RadioProgram(hour: 2, title: "98音樂風", host: "98DJ", isReplay: false),
        RadioProgram(hour: 3, title: "98音樂風", host: "98DJ", isReplay: false),
        RadioProgram(hour: 4, title: "98音樂風", host: "98DJ", isReplay: false),
        RadioProgram(hour: 5, title: "爵士之詩（重播）", host: "簡詩敏", isReplay: true),
        RadioProgram(hour: 6, title: "加油！強一點（重播）", host: "趙自強", isReplay: true),
        RadioProgram(hour: 7, title: "世界一把抓（重播）", host: "News98 主持群", isReplay: true),
        RadioProgram(hour: 8, title: "世界一把抓（重播）", host: "News98 主持群", isReplay: true),
        RadioProgram(hour: 9, title: "世界一把抓（重播）", host: "News98 主持群", isReplay: true),
        RadioProgram(hour: 10, title: "財經起床號（重播）", host: "陳鳳馨", isReplay: true),
        RadioProgram(hour: 11, title: "名醫On Call（重播）", host: "藥理詩詩", isReplay: true),
        RadioProgram(hour: 12, title: "全民On Call：全能狗S 寵物當家（重播）", host: "楊靜宇", isReplay: true),
        RadioProgram(hour: 13, title: "世界一把抓（重播）", host: "News98 主持群", isReplay: true),
        RadioProgram(hour: 14, title: "理財週末派", host: "林昌興", isReplay: false),
        RadioProgram(hour: 15, title: "週末投資吧", host: "林昌興", isReplay: false),
        RadioProgram(hour: 16, title: "菁彩12點（重播）", host: "尹乃菁", isReplay: true),
        RadioProgram(hour: 17, title: "支源錢線", host: "林昌興", isReplay: false),
        RadioProgram(hour: 18, title: "加油！強一點（重播）", host: "趙自強", isReplay: true),
        RadioProgram(hour: 19, title: "幸福號列車（重播）", host: "張曼娟", isReplay: true),
        RadioProgram(hour: 20, title: "幸福號列車（重播）", host: "張曼娟", isReplay: true),
        RadioProgram(hour: 21, title: "股市期皇后", host: "莊佳螢", isReplay: false),
        RadioProgram(hour: 22, title: "爵士之詩", host: "簡詩敏", isReplay: false),
        RadioProgram(hour: 23, title: "加油！強一點（重播）", host: "趙自強", isReplay: true)
    ]

    private static let sundayPrograms: [RadioProgram] = [
        RadioProgram(hour: 0, title: "超級玩樂大帝國（重播）", host: "姚舜", isReplay: true),
        RadioProgram(hour: 1, title: "周成功的生命科學", host: "周成功", isReplay: false),
        RadioProgram(hour: 2, title: "98音樂風", host: "慧怡", isReplay: false),
        RadioProgram(hour: 3, title: "98音樂風", host: "小魚", isReplay: false),
        RadioProgram(hour: 4, title: "98音樂風", host: "祐堂", isReplay: false),
        RadioProgram(hour: 5, title: "爵士之詩（重播）", host: "簡詩敏", isReplay: true),
        RadioProgram(hour: 6, title: "世界一把抓（重播）", host: "News98 主持群", isReplay: true),
        RadioProgram(hour: 7, title: "世界一把抓（重播）", host: "News98 主持群", isReplay: true),
        RadioProgram(hour: 8, title: "Evergreen 好聽的歌", host: "Jackson & Katy", isReplay: false),
        RadioProgram(hour: 9, title: "Evergreen 好聽的歌", host: "Jackson & Katy", isReplay: false),
        RadioProgram(hour: 10, title: "加油！強一點（重播）", host: "趙自強", isReplay: true),
        RadioProgram(hour: 11, title: "名醫On Call（重播）", host: "藥理詩詩", isReplay: true),
        RadioProgram(hour: 12, title: "世界一把抓（重播）", host: "News98 主持群", isReplay: true),
        RadioProgram(hour: 13, title: "世界一把抓（重播）", host: "News98 主持群", isReplay: true),
        RadioProgram(hour: 14, title: "超級玩樂大帝國", host: "姚舜", isReplay: false),
        RadioProgram(hour: 15, title: "超級玩樂大帝國", host: "姚舜", isReplay: false),
        RadioProgram(hour: 16, title: "財經起床號（重播）", host: "陳鳳馨", isReplay: true),
        RadioProgram(hour: 17, title: "財經一路發（重播）", host: "阮慕驊", isReplay: true),
        RadioProgram(hour: 18, title: "財經一路發（重播）", host: "阮慕驊", isReplay: true),
        RadioProgram(hour: 19, title: "全民On Call：呂秋遠時間（重播）", host: "呂秋遠", isReplay: true),
        RadioProgram(hour: 20, title: "Evergreen 好聽的歌（重播）", host: "Jackson & Katy", isReplay: true),
        RadioProgram(hour: 21, title: "Evergreen 好聽的歌（重播）", host: "Jackson & Katy", isReplay: true),
        RadioProgram(hour: 22, title: "爵士之詩", host: "簡詩敏", isReplay: false),
        RadioProgram(hour: 23, title: "超級玩樂大帝國（重播）", host: "姚舜", isReplay: true)
    ]
}
