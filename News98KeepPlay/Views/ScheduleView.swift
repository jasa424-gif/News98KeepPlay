import SwiftUI

struct ScheduleView: View {
    @EnvironmentObject private var engine: RadioAudioEngine
    @State private var selectedDay: ScheduleDay = News98Schedule.currentProgram().day

    private var todayInfo: (day: ScheduleDay, program: RadioProgram, progress: Double) {
        News98Schedule.currentProgram()
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                daySelectorBar
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(Color(uiColor: .secondarySystemGroupedBackground))

                Divider()

                ScrollViewReader { proxy in
                    List {
                        let items = News98Schedule.displayOrderedPrograms(for: selectedDay)
                        ForEach(items) { program in
                            let isLiveNow = (selectedDay == todayInfo.day && program.hour == engine.currentProgram.hour)
                            programRow(program: program, isLiveNow: isLiveNow)
                                .id(program.id)
                        }
                    }
                    .listStyle(.insetGrouped)
                    .onAppear {
                        scrollToLiveIfToday(proxy: proxy)
                    }
                }
            }
            .navigationTitle("九八新聞台節目表")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("今天") {
                        selectedDay = News98Schedule.currentProgram().day
                    }
                    .font(.subheadline)
                }
            }
        }
    }

    private var daySelectorBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(ScheduleDay.orderedCases) { day in
                    let isSelected = (day == selectedDay)
                    let isToday = (day == todayInfo.day)
                    Button {
                        selectedDay = day
                    } label: {
                        VStack(spacing: 2) {
                            Text(day.shortName)
                                .font(.subheadline.weight(isSelected ? .bold : .medium))
                            if isToday {
                                Circle()
                                    .fill(isSelected ? Color.white : Color.accentColor)
                                    .frame(width: 5, height: 5)
                            }
                        }
                        .frame(minWidth: 46, minHeight: 34)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            isSelected ? Color.accentColor : Color(uiColor: .tertiarySystemFill),
                            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                        )
                        .foregroundStyle(isSelected ? .white : .primary)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func programRow(program: RadioProgram, isLiveNow: Bool) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(program.timeRangeText)
                    .font(.caption.monospacedDigit().weight(.semibold))
                    .foregroundStyle(isLiveNow ? Color.accentColor : .secondary)

                if isLiveNow {
                    Text("LIVE")
                        .font(.caption2.weight(.heavy))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.accentColor, in: Capsule())
                }
            }
            .frame(width: 82, alignment: .leading)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(program.title)
                        .font(.body.weight(isLiveNow ? .bold : .medium))
                        .foregroundStyle(.primary)

                    if program.isReplay {
                        Text("重播")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color(uiColor: .tertiarySystemFill), in: Capsule())
                    }
                }

                Text("主持：\(program.host)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
        .listRowBackground(isLiveNow ? Color.accentColor.opacity(0.08) : nil)
    }

    private func scrollToLiveIfToday(proxy: ScrollViewProxy) {
        let info = todayInfo
        if selectedDay == info.day {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                withAnimation {
                    proxy.scrollTo(info.program.id, anchor: .center)
                }
            }
        }
    }
}
