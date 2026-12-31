import AVFoundation
import Combine
import Foundation
import MediaPlayer
import Network
import UIKit

/// 核心防干擾廣播音訊引擎
/// - 支援 AVAudioSession `.mixWithOthers`（滑其他 App / 遊戲 / 影片 / 網頁廣告時不斷播）
/// - 支援即時切換「鎖定畫面控制模式」（MPRemoteCommandCenter + MPNowPlayingInfoCenter）
/// - 支援通話／系統中斷後自動恢復、網路切換（Wi-Fi ↔ 5G）自動重連與看門狗保活
@MainActor
final class RadioAudioEngine: ObservableObject {

    // MARK: - Published UI State
    @Published private(set) var playbackState: PlaybackState = .stopped
    @Published private(set) var logs: [PlaybackLogEntry] = []
    @Published private(set) var isNetworkReachable: Bool = true
    @Published private(set) var currentProgram: RadioProgram
    @Published private(set) var nextProgram: RadioProgram
    @Published private(set) var programProgress: Double = 0
    @Published private(set) var taipeiClock: String = ""

    // MARK: - Persisted Settings
    @Published var playbackMode: AudioPlaybackMode {
        didSet {
            guard oldValue != playbackMode else { return }
            UserDefaults.standard.set(playbackMode.rawValue, forKey: Keys.playbackMode)
            applyAudioSessionForCurrentMode(reason: "切換模式為「\(playbackMode.title)」")
        }
    }

    @Published var autoReconnectEnabled: Bool {
        didSet {
            UserDefaults.standard.set(autoReconnectEnabled, forKey: Keys.autoReconnect)
        }
    }

    @Published var resumeOnHeadphoneUnplug: Bool {
        didSet {
            UserDefaults.standard.set(resumeOnHeadphoneUnplug, forKey: Keys.resumeOnUnplug)
        }
    }

    @Published var streamPreset: StreamPreset {
        didSet {
            guard oldValue != streamPreset else { return }
            UserDefaults.standard.set(streamPreset.rawValue, forKey: Keys.streamPreset)
            if userWantsPlaying {
                reconnectStream(reason: "切換串流線路：\(streamPreset.title)")
            }
        }
    }

    @Published var customStreamURL: String {
        didSet {
            UserDefaults.standard.set(customStreamURL, forKey: Keys.customStreamURL)
        }
    }

    /// App 內獨立音量（0.0...1.0），在混音模式下可單獨調整九八新聞台音量
    @Published var appVolume: Float {
        didSet {
            UserDefaults.standard.set(appVolume, forKey: Keys.appVolume)
            player?.volume = appVolume
        }
    }

    // MARK: - Private Audio & Monitoring Properties
    private var player: AVPlayer?
    private var playerItem: AVPlayerItem?
    private var playerStatusObservation: NSKeyValueObservation?
    private var itemStatusObservation: NSKeyValueObservation?
    private var notificationTokens: [NSObjectProtocol] = []
    private var remoteCommandTargets: [(MPRemoteCommand, Any)] = []

    private var userWantsPlaying: Bool = false
    private var isInSystemInterruption: Bool = false
    private var reconnectAttempt: Int = 0
    private var reconnectWorkItem: DispatchWorkItem?
    private var waitingSince: Date?

    private let networkMonitor = NWPathMonitor()
    private let networkQueue = DispatchQueue(label: "com.news98keepplay.network", qos: .utility)

    private var watchdogTimer: Timer?
    private var scheduleTimer: Timer?

    private enum Keys {
        static let playbackMode = "news98.playbackMode"
        static let autoReconnect = "news98.autoReconnect"
        static let resumeOnUnplug = "news98.resumeOnUnplug"
        static let streamPreset = "news98.streamPreset"
        static let customStreamURL = "news98.customStreamURL"
        static let appVolume = "news98.appVolume"
    }

    // MARK: - Init / Deinit
    init() {
        let defaults = UserDefaults.standard

        let savedMode = defaults.string(forKey: Keys.playbackMode).flatMap(AudioPlaybackMode.init(rawValue:))
        self.playbackMode = savedMode ?? .uninterruptedMix

        if defaults.object(forKey: Keys.autoReconnect) == nil {
            self.autoReconnectEnabled = true
        } else {
            self.autoReconnectEnabled = defaults.bool(forKey: Keys.autoReconnect)
        }

        self.resumeOnHeadphoneUnplug = defaults.bool(forKey: Keys.resumeOnUnplug)

        let savedPreset = defaults.string(forKey: Keys.streamPreset).flatMap(StreamPreset.init(rawValue:))
        self.streamPreset = savedPreset ?? .revmaPrimary

        self.customStreamURL = defaults.string(forKey: Keys.customStreamURL) ?? StreamPreset.revmaPrimary.defaultURLString

        if defaults.object(forKey: Keys.appVolume) == nil {
            self.appVolume = 1.0
        } else {
            self.appVolume = max(0.05, min(1.0, defaults.float(forKey: Keys.appVolume)))
        }

        let initialNow = News98Schedule.currentProgram()
        self.currentProgram = initialNow.program
        self.programProgress = initialNow.progress
        self.nextProgram = News98Schedule.nextProgram()
        self.taipeiClock = News98Schedule.taipeiClockString()

        setupSystemNotifications()
        setupNetworkMonitoring()
        startTimers()
        appendLog("引擎初始化完成（預設模式：\(playbackMode.title)）")
    }

    deinit {
        networkMonitor.cancel()
        watchdogTimer?.invalidate()
        scheduleTimer?.invalidate()
        reconnectWorkItem?.cancel()
        notificationTokens.forEach { NotificationCenter.default.removeObserver($0) }
    }

    // MARK: - Active Stream URL
    var activeStreamURL: URL? {
        let raw: String
        switch streamPreset {
        case .revmaPrimary, .revmaM4A:
            raw = streamPreset.defaultURLString
        case .custom:
            raw = customStreamURL.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return URL(string: raw)
    }

    // MARK: - Public Controls
    func togglePlayback() {
        if userWantsPlaying {
            stop()
        } else {
            play()
        }
    }

    func play() {
        guard let url = activeStreamURL else {
            playbackState = .failed("串流網址格式不正確，請到「設定」確認")
            appendLog("無法播放：串流網址無效", isWarning: true)
            return
        }

        userWantsPlaying = true
        isInSystemInterruption = false
        reconnectAttempt = 0
        reconnectWorkItem?.cancel()

        guard configureAudioSession() else {
            playbackState = .failed("音訊工作階段啟動失敗")
            return
        }

        configureRemoteCommandsIfNeeded()
        startFreshPlayer(with: url)
        appendLog("開始播放：\(url.host ?? url.absoluteString)")
    }

    func stop() {
        userWantsPlaying = false
        isInSystemInterruption = false
        reconnectAttempt = 0
        waitingSince = nil
        reconnectWorkItem?.cancel()
        reconnectWorkItem = nil

        teardownPlayer()
        clearNowPlayingInfo()
        playbackState = .stopped

        do {
            try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        } catch {
            // 停用失敗不影響 UI 狀態
        }
        appendLog("使用者手動停止播放")
    }

    func manualReconnect() {
        guard activeStreamURL != nil else {
            playbackState = .failed("串流網址格式不正確")
            return
        }
        userWantsPlaying = true
        isInSystemInterruption = false
        reconnectAttempt = 0
        reconnectStream(reason: "手動重新連線")
    }

    func clearLogs() {
        logs.removeAll()
    }

    // MARK: - Core AVAudioSession Configuration
    @discardableResult
    private func configureAudioSession() -> Bool {
        let session = AVAudioSession.sharedInstance()
        do {
            let options: AVAudioSession.CategoryOptions
            switch playbackMode {
            case .uninterruptedMix:
                // 關鍵設定：.mixWithOthers 讓其他 App 發出聲音時，系統不會中斷本 App 的音訊
                options = [.mixWithOthers]
            case .lockScreenControl:
                // 不含 .mixWithOthers 才能啟用鎖定畫面控制卡片與耳機線控
                options = []
            }
            try session.setCategory(.playback, mode: .default, options: options)
            try session.setActive(true)
            return true
        } catch {
            appendLog("AVAudioSession 設定失敗：\(error.localizedDescription)", isWarning: true)
            return false
        }
    }

    private func applyAudioSessionForCurrentMode(reason: String) {
        appendLog(reason)
        configureRemoteCommandsIfNeeded()

        guard userWantsPlaying else { return }
        if configureAudioSession() {
            if player?.timeControlStatus != .playing {
                player?.play()
            }
            updateNowPlayingInfo()
        }
    }

    // MARK: - AVPlayer Lifecycle
    private func startFreshPlayer(with url: URL) {
        teardownPlayer()
        playbackState = reconnectAttempt > 0 ? .reconnecting(attempt: reconnectAttempt) : .connecting
        waitingSince = Date()

        let asset = AVURLAsset(url: url)
        let item = AVPlayerItem(asset: asset)
        item.preferredForwardBufferDuration = 3.0

        let newPlayer = AVPlayer(playerItem: item)
        newPlayer.automaticallyWaitsToMinimizeStalling = true
        newPlayer.volume = appVolume
        newPlayer.actionAtItemEnd = .none

        self.playerItem = item
        self.player = newPlayer

        observePlayerAndItem(player: newPlayer, item: item)
        newPlayer.play()
        updateNowPlayingInfo()
    }

    private func teardownPlayer() {
        playerStatusObservation?.invalidate()
        playerStatusObservation = nil
        itemStatusObservation?.invalidate()
        itemStatusObservation = nil

        player?.pause()
        player?.replaceCurrentItem(with: nil)
        player = nil
        playerItem = nil
    }

    private func observePlayerAndItem(player: AVPlayer, item: AVPlayerItem) {
        playerStatusObservation = player.observe(\.timeControlStatus, options: [.new]) { [weak self] observedPlayer, _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.handleTimeControlStatusChange(observedPlayer.timeControlStatus)
            }
        }

        itemStatusObservation = item.observe(\.status, options: [.new]) { [weak self] observedItem, _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if observedItem.status == .failed {
                    let message = observedItem.error?.localizedDescription ?? "串流讀取錯誤"
                    self.appendLog("串流項目失敗：\(message)", isWarning: true)
                    self.scheduleAutoReconnect(reason: "串流失敗")
                }
            }
        }
    }

    private func handleTimeControlStatusChange(_ status: AVPlayer.TimeControlStatus) {
        guard userWantsPlaying else { return }

        switch status {
        case .playing:
            reconnectAttempt = 0
            waitingSince = nil
            isInSystemInterruption = false
            if playbackState != .playing {
                playbackState = .playing
                appendLog("串流已穩定播放")
            }
            updateNowPlayingInfo()

        case .waitingToPlayAtSpecifiedRate:
            if waitingSince == nil {
                waitingSince = Date()
            }
            if reconnectAttempt == 0 {
                playbackState = .connecting
            }

        case .paused:
            // 若非使用者主動停止，且未在系統通話中斷內，由自動恢復機制接手
            if !isInSystemInterruption && autoReconnectEnabled {
                appendLog("偵測到非預期暫停，準備恢復播放", isWarning: true)
                scheduleAutoReconnect(reason: "非預期暫停")
            }

        @unknown default:
            break
        }
    }

    // MARK: - Auto-Reconnect & Watchdog
    private func reconnectStream(reason: String) {
        guard userWantsPlaying, let url = activeStreamURL else { return }
        reconnectWorkItem?.cancel()
        appendLog("重新建立串流（\(reason)）")

        guard configureAudioSession() else {
            scheduleAutoReconnect(reason: "AudioSession 暫時忙碌")
            return
        }
        startFreshPlayer(with: url)
    }

    private func scheduleAutoReconnect(reason: String) {
        guard userWantsPlaying, autoReconnectEnabled else { return }

        reconnectWorkItem?.cancel()
        reconnectAttempt += 1

        // 指數退避：1.5s -> 3s -> 5s -> 8s -> 12s -> 15s
        let delays: [TimeInterval] = [1.5, 3.0, 5.0, 8.0, 12.0, 15.0]
        let delay = delays[min(reconnectAttempt - 1, delays.count - 1)]
        playbackState = .reconnecting(attempt: reconnectAttempt)

        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, self.userWantsPlaying else { return }
                self.reconnectStream(reason: "\(reason) #\(self.reconnectAttempt)")
            }
        }
        reconnectWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func startTimers() {
        // 每 5 秒檢查一次播放健康度，避免直播卡住或靜默暫停
        watchdogTimer = Timer.scheduledTimer(withTimeInterval: 5.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.runWatchdogCheck()
            }
        }

        // 每 30 秒更新一次目前節目與時間進度
        scheduleTimer = Timer.scheduledTimer(withTimeInterval: 30.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshScheduleClock()
            }
        }
    }

    private func runWatchdogCheck() {
        guard userWantsPlaying, autoReconnectEnabled, isNetworkReachable else { return }

        // 情境 1：處於系統中斷但對方 App 忘記發送 .ended（例如部分影音 App）
        // 透過嘗試重新啟用 AudioSession 探測系統是否已釋放通話／獨佔音訊
        if isInSystemInterruption {
            if configureAudioSession() {
                isInSystemInterruption = false
                appendLog("系統中斷已結束，看門狗自動恢復播放")
                reconnectStream(reason: "中斷後自動恢復")
            }
            return
        }

        // 情境 2：卡在 buffering 超過 12 秒 -> 重新取得直播 token 連線
        if let start = waitingSince, Date().timeIntervalSince(start) > 12.0 {
            waitingSince = nil
            appendLog("緩衝逾時（>12 秒），自動重連直播", isWarning: true)
            reconnectStream(reason: "緩衝逾時")
            return
        }

        // 情境 3：播放器無故變成 paused
        if let currentPlayer = player, currentPlayer.timeControlStatus == .paused, reconnectWorkItem == nil {
            appendLog("看門狗偵測到播放停止，嘗試自動續播", isWarning: true)
            if configureAudioSession() {
                currentPlayer.play()
                // 若 2 秒後仍未播放則重新建立串流
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
                    guard let self, self.userWantsPlaying, self.player?.timeControlStatus != .playing else { return }
                    self.reconnectStream(reason: "續播未啟動改為重連")
                }
            }
        }
    }

    private func refreshScheduleClock() {
        let nowInfo = News98Schedule.currentProgram()
        let programChanged = (nowInfo.program.id != currentProgram.id)
        currentProgram = nowInfo.program
        programProgress = nowInfo.progress
        nextProgram = News98Schedule.nextProgram()
        taipeiClock = News98Schedule.taipeiClockString()

        if programChanged && userWantsPlaying {
            updateNowPlayingInfo()
        }
    }

    // MARK: - System Notifications (Interruptions / Route Changes / Stalls)
    private func setupSystemNotifications() {
        let center = NotificationCenter.default

        // 1. 音訊中斷通知（通話、鬧鐘、獨佔影音 App）
        let interruptionToken = center.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] notification in
            Task { @MainActor [weak self] in
                self?.handleAudioInterruption(notification)
            }
        }
        notificationTokens.append(interruptionToken)

        // 2. 音訊輸出裝置變更（藍牙耳機、CarPlay、有線耳機）
        let routeToken = center.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] notification in
            Task { @MainActor [weak self] in
                self?.handleRouteChange(notification)
            }
        }
        notificationTokens.append(routeToken)

        // 3. 系統音訊服務重啟
        let resetToken = center.addObserver(
            forName: AVAudioSession.mediaServicesWereResetNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.appendLog("系統音訊服務重設，重建播放器", isWarning: true)
                if self.userWantsPlaying {
                    self.reconnectStream(reason: "音訊服務重設")
                }
            }
        }
        notificationTokens.append(resetToken)

        // 4. 串流卡頓通知
        let stallToken = center.addObserver(
            forName: .AVPlayerItemPlaybackStalled,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.userWantsPlaying else { return }
                self.appendLog("串流暫時停頓（網路波動），嘗試自動重連", isWarning: true)
                self.scheduleAutoReconnect(reason: "串流停頓")
            }
        }
        notificationTokens.append(stallToken)

        // 5. 串流異常中斷通知
        let failToken = center.addObserver(
            forName: .AVPlayerItemFailedToPlayToEndTime,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            Task { @MainActor [weak self] in
                guard let self, self.userWantsPlaying else { return }
                let err = notification.userInfo?[AVPlayerItemFailedToPlayToEndTimeErrorKey] as? Error
                self.appendLog("串流播放錯誤：\(err?.localizedDescription ?? "未知錯誤")", isWarning: true)
                self.scheduleAutoReconnect(reason: "播放錯誤")
            }
        }
        notificationTokens.append(failToken)

        // 6. 回到前景時檢查是否需要恢復
        let activeToken = center.addObserver(
            forName: UIApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.refreshScheduleClock()
                if self.userWantsPlaying && self.player?.timeControlStatus != .playing && self.autoReconnectEnabled {
                    self.reconnectStream(reason: "回到 App 自動確認連線")
                }
            }
        }
        notificationTokens.append(activeToken)
    }

    private func handleAudioInterruption(_ notification: Notification) {
        guard let userInfo = notification.userInfo,
              let typeRaw = userInfo[AVAudioSession.interruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: typeRaw) else {
            return
        }

        switch type {
        case .began:
            guard userWantsPlaying else { return }
            isInSystemInterruption = true
            playbackState = .interrupted("通話或獨佔音訊")
            appendLog("收到系統高優先權中斷（如通話／獨佔影音），等待結束後自動續播", isWarning: true)

        case .ended:
            guard userWantsPlaying else { return }
            isInSystemInterruption = false
            if autoReconnectEnabled {
                appendLog("系統中斷結束，正在自動恢復九八新聞台直播")
                // 稍等 0.6 秒讓系統完成音訊路由切換再重啟串流，成功率最高
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
                    guard let self, self.userWantsPlaying else { return }
                    self.reconnectStream(reason: "通話／中斷結束自動續播")
                }
            } else {
                playbackState = .stopped
                userWantsPlaying = false
            }

        @unknown default:
            break
        }
    }

    private func handleRouteChange(_ notification: Notification) {
        guard let userInfo = notification.userInfo,
              let reasonRaw = userInfo[AVAudioSession.routeChangeReasonKey] as? UInt,
              let reason = AVAudioSession.RouteChangeReason(rawValue: reasonRaw) else {
            return
        }

        switch reason {
        case .oldDeviceUnavailable:
            guard userWantsPlaying else { return }
            if resumeOnHeadphoneUnplug {
                appendLog("耳機／藍牙已中斷，依設定自動改由手機喇叭繼續播放")
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
                    guard let self, self.userWantsPlaying else { return }
                    if self.configureAudioSession() {
                        self.player?.play()
                    }
                }
            } else {
                appendLog("耳機／藍牙已中斷，已暫停播放（可在設定改為繼續播放）")
                stop()
            }

        case .newDeviceAvailable:
            if userWantsPlaying {
                appendLog("已切換至新音訊裝置（耳機／藍牙）並維持播放")
                if player?.timeControlStatus != .playing {
                    player?.play()
                }
            }

        default:
            break
        }
    }

    // MARK: - Network Monitoring (Wi-Fi <-> 5G)
    private func setupNetworkMonitoring() {
        networkMonitor.pathUpdateHandler = { [weak self] path in
            let reachable = (path.status == .satisfied)
            Task { @MainActor [weak self] in
                guard let self else { return }
                let wasReachable = self.isNetworkReachable
                self.isNetworkReachable = reachable

                if !reachable && self.userWantsPlaying {
                    self.appendLog("網路已中斷，等待連線恢復...", isWarning: true)
                    self.playbackState = .reconnecting(attempt: max(1, self.reconnectAttempt))
                } else if reachable && !wasReachable && self.userWantsPlaying && self.autoReconnectEnabled {
                    self.appendLog("網路已恢復，立即重新連線直播")
                    self.reconnectAttempt = 0
                    self.reconnectStream(reason: "網路恢復")
                }
            }
        }
        networkMonitor.start(queue: networkQueue)
    }

    // MARK: - Lock Screen / Remote Control (Only in .lockScreenControl Mode)
    private func configureRemoteCommandsIfNeeded() {
        let center = MPRemoteCommandCenter.shared()

        // 先移除既有監聽避免重複註冊
        for (command, token) in remoteCommandTargets {
            command.removeTarget(token)
        }
        remoteCommandTargets.removeAll()

        switch playbackMode {
        case .uninterruptedMix:
            center.playCommand.isEnabled = false
            center.pauseCommand.isEnabled = false
            center.togglePlayPauseCommand.isEnabled = false
            UIApplication.shared.endReceivingRemoteControlEvents()
            clearNowPlayingInfo()

        case .lockScreenControl:
            UIApplication.shared.beginReceivingRemoteControlEvents()

            center.playCommand.isEnabled = true
            let playToken = center.playCommand.addTarget { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.play()
                }
                return .success
            }
            remoteCommandTargets.append((center.playCommand, playToken))

            center.pauseCommand.isEnabled = true
            let pauseToken = center.pauseCommand.addTarget { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.stop()
                }
                return .success
            }
            remoteCommandTargets.append((center.pauseCommand, pauseToken))

            center.togglePlayPauseCommand.isEnabled = true
            let toggleToken = center.togglePlayPauseCommand.addTarget { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.togglePlayback()
                }
                return .success
            }
            remoteCommandTargets.append((center.togglePlayPauseCommand, toggleToken))

            updateNowPlayingInfo()
        }
    }

    private func updateNowPlayingInfo() {
        guard playbackMode == .lockScreenControl else {
            clearNowPlayingInfo()
            return
        }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: currentProgram.title,
            MPMediaItemPropertyArtist: "九八新聞台 FM 98.1 • \(currentProgram.host)",
            MPMediaItemPropertyAlbumTitle: "News98 現場直播",
            MPNowPlayingInfoPropertyIsLiveStream: true,
            MPNowPlayingInfoPropertyPlaybackRate: playbackState == .playing ? 1.0 : 0.0
        ]
        if let appIcon = UIImage(named: "AppIcon") {
            let artwork = MPMediaItemArtwork(boundsSize: appIcon.size) { _ in appIcon }
            info[MPMediaItemPropertyArtwork] = artwork
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    private func clearNowPlayingInfo() {
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    // MARK: - Logging
    private func appendLog(_ message: String, isWarning: Bool = false) {
        let entry = PlaybackLogEntry(timestamp: Date(), message: message, isWarning: isWarning)
        logs.insert(entry, at: 0)
        if logs.count > 60 {
            logs.removeLast(logs.count - 60)
        }
    }
}
