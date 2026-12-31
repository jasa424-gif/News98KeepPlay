import SwiftUI

@main
struct News98KeepPlayApp: App {
    @StateObject private var audioEngine = RadioAudioEngine()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(audioEngine)
        }
    }
}
