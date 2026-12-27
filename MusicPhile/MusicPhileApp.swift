import SwiftUI
import MusicphileCore

@main
struct MusicPhileApp: App {
    private let client: InnerTubeClient
    @State private var playback: PlaybackService
    @State private var history: PlayHistory
    @State private var libraryStore: LibraryStore
    @State private var playlistStore: UserPlaylistStore

    init() {
        let client = InnerTubeClient()
        let playback = PlaybackService(client: client)
        playback.nowPlayingController = NowPlayingController(playback: playback)
        self.client = client
        _playback = State(initialValue: playback)
        _history = State(initialValue: PlayHistory(playback: playback))
        _libraryStore = State(initialValue: LibraryStore())
        _playlistStore = State(initialValue: UserPlaylistStore())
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
        .defaultSize(width: 1000, height: 640)
    }
}
