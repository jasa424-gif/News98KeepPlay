import Foundation

/// 播放模式：決定本 App 與其他 iOS App 的音訊互動方式
enum AudioPlaybackMode: String, CaseIterable, Identifiable {
    /// 防干擾混音模式：使用 .mixWithOthers，滑其他 App／看短片／玩遊戲時不會停止播放
    case uninterruptedMix
    /// 鎖定畫面控制模式：支援鎖定畫面與耳機按鈕控制，並在其他音訊結束後自動續播
    case lockScreenControl

    var id: String { rawValue }

    var title: String {
        switch self {
        case .uninterruptedMix:
            return "防干擾混音"
        case .lockScreenControl:
            return "鎖屏控制"
        }
    }

    var shortDescription: String {
        switch self {
        case .uninterruptedMix:
            return "滑社群、看網頁、玩遊戲或收通知時照樣播放不中斷（鎖屏仍可背景播放，但系統會隱藏鎖屏按鈕）。"
        case .lockScreenControl:
            return "顯示鎖定畫面播放卡片並支援藍牙／耳機按鈕；被其他影音中斷後會自動恢復播放。"
        }
    }

    var iconName: String {
        switch self {
        case .uninterruptedMix:
            return "shield.checkered"
        case .lockScreenControl:
            return "lock.rectangle.on.rectangle"
        }
    }
}

/// 直播串流線路設定
enum StreamPreset: String, CaseIterable, Identifiable {
    case revmaPrimary
    case revmaM4A
    case custom

    var id: String { rawValue }

    var title: String {
        switch self {
        case .revmaPrimary:
            return "主線路（News98 AAC 直播）"
        case .revmaM4A:
            return "備用線路（News98 M4A 直播）"
        case .custom:
            return "自訂串流網址"
        }
    }

    var defaultURLString: String {
        switch self {
        case .revmaPrimary:
            return "https://stream.rcs.revma.com/pntx1639ntzuv"
        case .revmaM4A:
            return "https://stream.rcs.revma.com/pntx1639ntzuv.m4a"
        case .custom:
            return ""
        }
    }
}

/// 播放器狀態
enum PlaybackState: Equatable {
    case stopped
    case connecting
    case playing
    case interrupted(String)
    case reconnecting(attempt: Int)
    case failed(String)

    var label: String {
        switch self {
        case .stopped:
            return "已停止"
        case .connecting:
            return "正在連線..."
        case .playing:
            return "直播播放中"
        case .interrupted(let reason):
            return "暫時中斷：\(reason)"
        case .reconnecting(let attempt):
            return "自動重連中（第 \(attempt) 次）..."
        case .failed(let message):
            return "連線失敗：\(message)"
        }
    }

    var isActiveIntent: Bool {
        switch self {
        case .connecting, .playing, .interrupted, .reconnecting:
            return true
        case .stopped, .failed:
            return false
        }
    }
}

/// 診斷日誌項目
struct PlaybackLogEntry: Identifiable {
    let id = UUID()
    let timestamp: Date
    let message: String
    let isWarning: Bool

    var formattedTime: String {
        PlaybackLogEntry.formatter.string(from: timestamp)
    }

    private static let formatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "HH:mm:ss"
        df.timeZone = TimeZone(identifier: "Asia/Taipei") ?? .current
        return df
    }()
}
