import SwiftUI
import MusicphileCore

/// Lista completa de canciones de un artista. Se abre desde la cabecera
/// «Top canciones» de `ArtistDetailView` y usa el mismo `TrackTable` con el
/// contexto de cola del artista.
struct ArtistTopSongsView: View {
    let client: InnerTubeClient
    @ObservedObject var playback: PlaybackService
    @ObservedObject var libraryStore: LibraryStore
    let artistName: String
    let songs: [Track]

    @State private var likedTrackIDs: Set<String> = []

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Top canciones de \(artistName)")
                    .font(.title2)
                    .frame(maxWidth: .infinity, alignment: .leading)

                if songs.isEmpty {
                    StatusMessageView(info: "Este artista no tiene canciones disponibles.")
                } else {
                    TrackTable(
                        tracks: songs,
                        currentTrackID: playback.nowPlaying?.id,
                        currentDuration: playback.duration,
                        onPlay: { index, _ in
                            guard songs.indices.contains(index) else { return }
                            Task { await playback.play(songs, startingAt: index) }
                        },
                        onPlayNext: { playback.playNext($0) },
                        onAddToQueue: { playback.addToQueue($0) },
                        likedTrackIDs: likedTrackIDs,
                        onToggleLike: { track in
                            libraryStore.toggleLike(track)
                        }
                    )
                }
            }
            .padding(24)
        }
        .frame(minWidth: 480, minHeight: 420)
        .navigationTitle("\(artistName) — Top canciones")
        .task {
            likedTrackIDs = Set(libraryStore.likedSongs.map(\.id))
        }
    }
}
