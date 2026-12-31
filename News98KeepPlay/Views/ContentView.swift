import SwiftUI

struct ContentView: View {
    @State private var selectedTab: Int = 0

    var body: some View {
        TabView(selection: $selectedTab) {
            PlayerView()
                .tabItem {
                    Label("直播", systemImage: "radio.fill")
                }
                .tag(0)

            ScheduleView()
                .tabItem {
                    Label("節目表", systemImage: "calendar.badge.clock")
                }
                .tag(1)

            SettingsView()
                .tabItem {
                    Label("設定與日誌", systemImage: "slider.horizontal.3")
                }
                .tag(2)
        }
        .tint(Color("AccentColor"))
    }
}
