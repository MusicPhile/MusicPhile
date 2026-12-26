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
    private let client = InnerTubeClient()
    @State private var playback: PlaybackService

    init() {
        let client = InnerTubeClient()
        _playback = State(initialValue: PlaybackService(client: client))
    }

    var body: some Scene {
        WindowGroup {
            SpikeView(client: client, playback: playback)
        }
    }
}
