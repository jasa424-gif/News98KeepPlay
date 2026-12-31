import Combine
import SwiftUI

struct PlayerView: View {
    @EnvironmentObject private var engine: RadioAudioEngine

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    stationHeaderCard
                    playbackModeCard
                    mainControlsCard
                    independentVolumeCard
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("九八不斷播")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    networkBadge
                }
            }
        }
    }

    // MARK: - 1. 電台與目前節目卡片
    private var stationHeaderCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center) {
                HStack(spacing: 8) {
                    Circle()
                        .fill(statusDotColor)
                        .frame(width: 10, height: 10)
                    Text("FM 98.1 九八新聞台")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white.opacity(0.95))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(.white.opacity(0.16), in: Capsule())

                Spacer()

                LiveWaveformView(isAnimating: engine.playbackState == .playing)
                    .frame(width: 28, height: 18)
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(engine.taipeiClock)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.white.opacity(0.8))
                    if engine.currentProgram.isReplay {
                        Text("重播")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(.white.opacity(0.24), in: Capsule())
                    }
                }

                Text(engine.currentProgram.title)
                    .font(.title2.weight(.bold))
                    .foregroundStyle(.white)
                    .lineLimit(2)

                Text("主持：\(engine.currentProgram.host)")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.88))
            }

            // 節目進度條
            VStack(alignment: .leading, spacing: 4) {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(.white.opacity(0.22))
                            .frame(height: 5)
                        Capsule()
                            .fill(.white)
                            .frame(width: max(6, geo.size.width * engine.programProgress), height: 5)
                    }
                }
                .frame(height: 5)

                HStack {
                    Text(engine.currentProgram.timeRangeText)
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.white.opacity(0.75))
                    Spacer()
                    Text("下個節目：\(engine.nextProgram.title)")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.78))
                        .lineLimit(1)
                }
            }
        }
        .padding(18)
        .background(
            LinearGradient(
                colors: [
                    Color(red: 0.78, green: 0.11, blue: 0.16),
                    Color(red: 0.45, green: 0.06, blue: 0.11)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 22, style: .continuous)
        )
        .shadow(color: Color.red.opacity(0.22), radius: 10, x: 0, y: 6)
    }

    // MARK: - 2. 防干擾混音／鎖屏控制切換卡片
    private var playbackModeCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("防干擾播放模式", systemImage: engine.playbackMode.iconName)
                    .font(.headline)
                Spacer()
                if engine.playbackMode == .uninterruptedMix {
                    Text("防中斷已啟用")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.green)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.green.opacity(0.14), in: Capsule())
                }
            }

            Picker("播放模式", selection: $engine.playbackMode) {
                ForEach(AudioPlaybackMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            Text(engine.playbackMode.shortDescription)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    // MARK: - 3. 主播放控制區
    private var mainControlsCard: some View {
        VStack(spacing: 16) {
            HStack(spacing: 8) {
                if engine.playbackState == .connecting || isReconnectingState {
                    ProgressView()
                        .controlSize(.small)
                }
                Text(engine.playbackState.label)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(statusTextColor)
            }

            HStack(spacing: 28) {
                // 手動重連按鈕
                Button {
                    engine.manualReconnect()
                } label: {
                    VStack(spacing: 6) {
                        Image(systemName: "arrow.clockwise.circle.fill")
                            .font(.system(size: 36))
                            .foregroundStyle(.secondary)
                        Text("重連")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("重新連線串流")

                // 大尺寸播放 / 停止主按鈕
                Button {
                    engine.togglePlayback()
                } label: {
                    ZStack {
                        Circle()
                            .fill(engine.playbackState.isActiveIntent ? Color(red: 0.82, green: 0.14, blue: 0.18) : Color.accentColor)
                            .frame(width: 88, height: 88)
                            .shadow(color: Color.red.opacity(0.28), radius: 10, x: 0, y: 5)

                        Image(systemName: engine.playbackState.isActiveIntent ? "stop.fill" : "play.fill")
                            .font(.system(size: 34, weight: .bold))
                            .foregroundStyle(.white)
                            .offset(x: engine.playbackState.isActiveIntent ? 0 : 3)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(engine.playbackState.isActiveIntent ? "停止播放" : "開始播放九八新聞台")

                // 自動保活狀態指示
                VStack(spacing: 6) {
                    Image(systemName: engine.autoReconnectEnabled ? "bolt.shield.fill" : "bolt.slash.fill")
                        .font(.system(size: 34))
                        .foregroundStyle(engine.autoReconnectEnabled ? .green : .secondary)
                    Text(engine.autoReconnectEnabled ? "自動續播" : "未自動續播")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
        .padding(.horizontal, 16)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    // MARK: - 4. App 內獨立音量滑桿（混音時特別實用）
    private var independentVolumeCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("電台獨立音量", systemImage: "speaker.wave.2.fill")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text("\(Int(engine.appVolume * 100))%")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 12) {
                Image(systemName: "speaker.fill")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Slider(value: $engine.appVolume, in: 0.05...1.0, step: 0.05)
                Image(systemName: "speaker.wave.3.fill")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Text("混音播放時，可單獨調整九八新聞台相對於其他 App 的音量比例。")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    // MARK: - Helpers
    private var networkBadge: some View {
        HStack(spacing: 4) {
            Image(systemName: engine.isNetworkReachable ? "wifi" : "wifi.slash")
                .font(.caption)
            Text(engine.isNetworkReachable ? "連線正常" : "無網路")
                .font(.caption2.weight(.medium))
        }
        .foregroundStyle(engine.isNetworkReachable ? Color.secondary : Color.orange)
    }

    private var isReconnectingState: Bool {
        if case .reconnecting = engine.playbackState { return true }
        return false
    }

    private var statusDotColor: Color {
        switch engine.playbackState {
        case .playing: return .green
        case .connecting, .reconnecting: return .yellow
        case .interrupted: return .orange
        case .failed: return .red
        case .stopped: return .white.opacity(0.45)
        }
    }

    private var statusTextColor: Color {
        switch engine.playbackState {
        case .playing: return .primary
        case .failed: return .red
        case .interrupted, .reconnecting: return .orange
        case .connecting, .stopped: return .secondary
        }
    }
}

/// 簡易動態音波視覺指示
private struct LiveWaveformView: View {
    let isAnimating: Bool
    @State private var phase: Bool = false

    var body: some View {
        HStack(alignment: .bottom, spacing: 3) {
            bar(minH: 4, maxH: 14, delay: 0.0)
            bar(minH: 6, maxH: 18, delay: 0.15)
            bar(minH: 4, maxH: 12, delay: 0.3)
            bar(minH: 5, maxH: 16, delay: 0.1)
        }
        .onAppear {
            if isAnimating { phase = true }
        }
        .onReceive(Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()) { _ in
            if isAnimating {
                withAnimation(.easeInOut(duration: 0.45)) {
                    phase.toggle()
                }
            } else if phase {
                phase = false
            }
        }
    }

    private func bar(minH: CGFloat, maxH: CGFloat, delay: Double) -> some View {
        Capsule()
            .fill(.white.opacity(isAnimating ? 0.95 : 0.35))
            .frame(width: 4, height: isAnimating ? (phase ? maxH : minH) : 5)
            .animation(.easeInOut(duration: 0.4).delay(delay), value: phase)
    }
}
