import SwiftUI
import SwiftData
import AVFoundation

@main
struct HanimePlayerApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    let modelContainer: ModelContainer

    init() {
        do {
            modelContainer = try ModelContainer(for:
                WatchHistoryItem.self,
                DownloadRecord.self,
                DownloadGroup.self
            )
        } catch {
            fatalError("SwiftData container failed: \(error)")
        }

        // Configure audio session for background playback
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        try? AVAudioSession.sharedInstance().setActive(true)
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .modelContainer(modelContainer)
                .onAppear {
                    DownloadManager.shared.modelContext = modelContainer.mainContext
                }
        }
        .backgroundTask(.urlSession(downloadBackgroundSessionID)) {
            DownloadManager.shared.handleBackgroundEvents()
        }
    }
}
