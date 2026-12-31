import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var engine: RadioAudioEngine
    @State private var draftCustomURL: String = ""
    @State private var showSavedToast: Bool = false

    var body: some View {
        NavigationStack {
            Form {
                // 1. 音訊防干擾與保活設定
                Section {
                    Picker("預設播放模式", selection: $engine.playbackMode) {
                        ForEach(AudioPlaybackMode.allCases) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }

                    Toggle("斷線／講完電話自動恢復播放", isOn: $engine.autoReconnectEnabled)

                    Toggle("拔除耳機或藍牙斷線後仍繼續播放", isOn: $engine.resumeOnHeadphoneUnplug)
                } header: {
                    Text("防干擾與保活機制")
                } footer: {
                    Text("在「防干擾混音」模式下，本 App 使用 iOS AVAudioSession 的 mixWithOthers，其他 App 播放聲音或通知時不會中斷廣播。若遇接聽電話等最高優先權中斷，開啟自動恢復後會在通話結束自動續播。")
                }

                // 2. 串流線路設定
                Section {
                    Picker("直播線路", selection: $engine.streamPreset) {
                        ForEach(StreamPreset.allCases) { preset in
                            Text(preset.title).tag(preset)
                        }
                    }

                    if engine.streamPreset == .custom {
                        TextField("https://...", text: $draftCustomURL)
                            .keyboardType(.URL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()

                        Button("套用自訂串流網址") {
                            engine.customStreamURL = draftCustomURL.trimmingCharacters(in: .whitespacesAndNewlines)
                            showSavedToast = true
                            if engine.playbackState.isActiveIntent {
                                engine.manualReconnect()
                            }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                                showSavedToast = false
                            }
                        }

                        if showSavedToast {
                            Text("已儲存自訂串流網址")
                                .font(.caption)
                                .foregroundStyle(.green)
                        }
                    } else if let currentURL = engine.activeStreamURL {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("目前串流位址")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text(currentURL.absoluteString)
                                .font(.caption2.monospaced())
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                        }
                    }
                } header: {
                    Text("九八新聞台直播來源")
                } footer: {
                    Text("若未來九八新聞台更換官方直播線路，可切換「備用線路」或選擇「自訂串流網址」直接貼入新位址，無需重新編譯 App。")
                }

                // 3. 播放與中斷恢復診斷日誌
                Section {
                    if engine.logs.isEmpty {
                        Text("尚無播放事件記錄")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(engine.logs) { entry in
                            HStack(alignment: .top, spacing: 8) {
                                Text(entry.formattedTime)
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(.secondary)
                                    .frame(width: 58, alignment: .leading)

                                Text(entry.message)
                                    .font(.caption)
                                    .foregroundStyle(entry.isWarning ? .orange : .primary)
                            }
                        }
                    }
                } header: {
                    HStack {
                        Text("防干擾事件診斷日誌")
                        Spacer()
                        if !engine.logs.isEmpty {
                            Button("清除") {
                                engine.clearLogs()
                            }
                            .font(.caption)
                        }
                    }
                }
            }
            .navigationTitle("設定與日誌")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                draftCustomURL = engine.customStreamURL
            }
        }
    }
}
