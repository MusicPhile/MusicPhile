//
//  MusicPhileApp.swift
//  MusicPhile
//
//  Created by Rodrigo Imeri  on 25/12/26.
//
import SwiftUI
import MusicphileCore

@main
struct MusicphileApp: App {
    private let client: InnerTubeClient
    @State private var playback: PlaybackService

    init() {
        let client = InnerTubeClient()
        let playback = PlaybackService(client: client)
        playback.nowPlayingController = NowPlayingController(playback: playback)
        self.client = client
        _playback = State(initialValue: playback)
        ImageLoader.scheduleStartupDiskCleanup()
    }

    var body: some Scene {
        WindowGroup {
            SpikeView(client: client, playback: playback)
        }
        .defaultSize(width: 1000, height: 640)
    }
}
