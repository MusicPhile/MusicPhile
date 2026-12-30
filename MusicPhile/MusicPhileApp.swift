import SwiftUI
import MusicphileCore

@main
struct MusicPhileApp: App {
    private let client: InnerTubeClient
    @StateObject private var playback: PlaybackService
    @StateObject private var history: PlayHistory
    @StateObject private var libraryStore: LibraryStore
    @StateObject private var playlistStore: UserPlaylistStore

    init() {
        let client = InnerTubeClient()
        let playback = PlaybackService(client: client)
        playback.nowPlayingController = NowPlayingController(playback: playback)
        self.client = client
        _playback = StateObject(wrappedValue: playback)
        _history = StateObject(wrappedValue: PlayHistory(playback: playback))
        _libraryStore = StateObject(wrappedValue: LibraryStore())
        _playlistStore = StateObject(wrappedValue: UserPlaylistStore())
        ImageLoader.scheduleStartupDiskCleanup()
    }

    var body: some Scene {
        WindowGroup {
            SpikeView(
                client: client,
                playback: playback,
                history: history,
                libraryStore: libraryStore,
                playlistStore: playlistStore
            )
        }
        .applyWindowDefaults()

        Settings {
            SettingsView()
        }
    }
}

private extension Scene {
    func applyWindowDefaults() -> some Scene {
        if #available(macOS 13.0, *) {
            return defaultSize(width: 1100, height: 720)
                .windowResizability(.contentMinSize)
        } else {
            return self
        }
    }
}
