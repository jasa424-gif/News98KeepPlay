# 九八不斷播（News98KeepPlay）iOS App

專為 **九八新聞台（News98 FM 98.1）** 打造的原生 iPhone 廣播收聽 App，核心解決原版 App 容易被其他 App 音訊打斷並停止播放的問題。

---

## 核心特色

1. **🛡️ 防干擾混音模式（預設啟用）**
   - 透過 iOS `AVAudioSession` 設定 `.playback` + `.mixWithOthers`。
   - 滑 Facebook / Instagram / LINE 短片、看網頁廣告、玩遊戲、聽導航語音或收到通知時，**九八新聞台照常播放不中斷**。
   - 鎖定螢幕或切換到背景時仍會持續播放（已開啟 `UIBackgroundModes: audio`）。
   - 內建 **電台獨立音量滑桿**，混音時可單獨調整九八新聞台與其他 App 的音量比例。

2. **🔒 一鍵切換「鎖定畫面控制模式」**
   - 隨時可在主畫面切換為「鎖屏控制」模式，於鎖定畫面／動態島顯示目前節目名稱與主持人，並支援耳機／藍牙線控。
   - 即使在此模式下被其他影音中斷，結束後也會自動續播。

3. **⚡ 斷線／講完電話自動恢復與看門狗保活**
   - 監聽電話與系統高優先權音訊中斷（`AVAudioSession.interruptionNotification`），通話結束後自動重新連線直播。
   - 監聽網路變化（`NWPathMonitor`），Wi-Fi 與 5G 切換或搭捷運短暫斷訊後自動無縫重連。
   - 內建每 5 秒健康度檢查，緩衝卡住或非預期暫停時自動重新取得直播串流。

4. **📅 完整九八新聞台 24 小時每日節目表**
   - 依台北時間（`Asia/Taipei`）自動對應目前播放節目、主持人、時段進度條與下個節目。
   - 支援瀏覽週一至週日完整節目表並自動標示 `LIVE` 現正播出時段。

5. **🔧 可切換／自訂直播串流網址**
   - 內建已驗證的 News98 直播主線路與備用線路，並支援「自訂串流網址」，未來即使電台更換網址也不必重新編譯 App。

---

## 在 Mac 上用 Xcode 安裝到 iPhone 的步驟

### 事前準備
- 一台安裝了 **Xcode 14 或以上版本** 的 Mac（免費從 Mac App Store 下載）。
- 一條可傳輸資料的傳輸線將 iPhone 連接到 Mac。
- 一般 **免費 Apple ID** 即可（免費帳號每 7 天需重插一次 Mac 點執行續期；若您有 Apple Developer 付費帳號則可維持一年）。

### 安裝步驟
1. **開啟專案**
   - 將整個 `News98KeepPlay` 資料夾放到 Mac 上，雙擊打開 `News98KeepPlay.xcodeproj`。
2. **設定簽章（Signing）**
   - 點選左側最上層藍色圖示的 `News98KeepPlay` 專案。
   - 選擇 TARGETS 下的 `News98KeepPlay` → 切換到 **Signing & Capabilities** 分頁。
   - 確認已勾選 **Automatically manage signing**。
   - 在 **Team** 下拉選單選擇你的 Apple ID（若尚未登入，點 `Add Account...` 登入 Apple ID）。
   - 將 **Bundle Identifier**（預設 `com.personal.News98KeepPlay`）改成個人專屬名稱，例如 `com.你的名字.News98KeepPlay`（避免與他人重複）。
3. **開啟 iPhone 開發者模式**（僅第一次需要）
   - 將 iPhone 接上 Mac，在手機點擊「信任這部電腦」。
   - 在 iPhone 開啟：**設定 → 隱私權與安全性 → 開發者模式 → 開啟**（開啟後手機會重新開機）。
4. **編譯並安裝到 iPhone**
   - 在 Xcode 頂端工具列選擇你的 iPhone 作為執行裝置。
   - 按下左上角播放按鈕 **▶（或快捷鍵 `⌘R`）**，等待幾秒編譯完成，App 就會出現在你的 iPhone 桌面上！
5. **信任開發者憑證**（僅第一次安裝需要）
   - 若第一次打開 App 提示「不受信任的開發者」，請到 iPhone 的：**設定 → 一般 → VPN 與裝置管理 → 點選你的 Apple ID → 信任**，之後即可直接開啟使用。

---

## 專案結構

- `News98KeepPlay/Audio/RadioAudioEngine.swift`：核心防干擾音訊引擎（`AVAudioSession` 混音、斷線重連、中斷恢復、網路監聽、鎖屏控制）
- `News98KeepPlay/Models/AudioPlaybackMode.swift`：播放模式、串流線路與診斷日誌模型
- `News98KeepPlay/Models/ProgramSchedule.swift`：九八新聞台 7 天 24 小時節目表（台北時區）
- `News98KeepPlay/Views/PlayerView.swift`：直播主畫面（節目卡片、模式切換、獨立音量）
- `News98KeepPlay/Views/ScheduleView.swift`：每日節目表頁面
- `News98KeepPlay/Views/SettingsView.swift`：保活設定、串流切換與事件診斷日誌
- `News98KeepPlay/Info.plist`：背景音訊權限（`UIBackgroundModes: audio`）與顯示名稱設定
