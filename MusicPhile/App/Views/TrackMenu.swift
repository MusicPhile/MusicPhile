import MusicphileCore
import SwiftUI

/// Elementos del menú de opciones (`...` y clic derecho) compartidos entre
/// `TrackTable` y `BottomPlayerBar`. Solo muestra las acciones disponibles.
struct TrackMenuItems: View {
    let track: Track
    let onPlayNext: ((Track) -> Void)?
    let onAddToQueue: ((Track) -> Void)?
    let playlistStore: UserPlaylistStore?
    let isLiked: Bool
    let onToggleLike: ((Track) -> Void)?
    let onRemoveFromPlaylist: ((Track) -> Void)?

    init(
        track: Track,
        onPlayNext: ((Track) -> Void)? = nil,
        onAddToQueue: ((Track) -> Void)? = nil,
        playlistStore: UserPlaylistStore? = nil,
        isLiked: Bool = false,
        onToggleLike: ((Track) -> Void)? = nil,
        onRemoveFromPlaylist: ((Track) -> Void)? = nil
    ) {
        self.track = track
        self.onPlayNext = onPlayNext
        self.onAddToQueue = onAddToQueue
        self.playlistStore = playlistStore
        self.isLiked = isLiked
        self.onToggleLike = onToggleLike
        self.onRemoveFromPlaylist = onRemoveFromPlaylist
    }

    var body: some View {
        if let onPlayNext {
            Button("Play next") { onPlayNext(track) }
        }
        if let onAddToQueue {
            Button("Add to queue") { onAddToQueue(track) }
        }
        if let playlistStore, !track.id.isEmpty {
            Menu("Add to playlist") {
                ForEach(playlistStore.playlists) { playlist in
                    Button(playlist.name) {
                        playlistStore.addTrack(track, to: playlist.id)
                    }
                }
                if !playlistStore.playlists.isEmpty {
                    Divider()
                }
                Button("New playlist…") {
                    if let created = playlistStore.createPlaylist(name: "Nueva playlist") {
                        playlistStore.addTrack(track, to: created.id)
                    }
                }
            }
        }
        if let onToggleLike {
            Button(isLiked ? "Remove like" : "Like") {
                onToggleLike(track)
            }
        }
        if let onRemoveFromPlaylist {
            Button("Quitar de la playlist", role: .destructive) {
                onRemoveFromPlaylist(track)
            }
        }
    }
}
