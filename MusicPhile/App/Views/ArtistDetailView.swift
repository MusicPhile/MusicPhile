import SwiftUI
import MusicphileCore

/// Detalle plano de un artista. Si no hay `browseId`, muestra la cabecera con
/// los datos disponibles en la biblioteca y las canciones del artista.
struct ArtistDetailView: View {
    let client: InnerTubeClient
    let playback: PlaybackService
    let libraryStore: LibraryStore
    let name: String
    let browseId: String?
    let thumbnailURL: URL?
    let songs: [Track]

    @State private var loadState: LoadState = .loading
    @State private var reloadID = 0

    private enum LoadState {
        case loading
        case loaded(Artist)
        case unavailable
        case structureMismatch
        case failed(MusicphileError)
    }

    var body: some View {
        content
            .frame(minWidth: 480, minHeight: 420)
            .task(id: reloadID) {
                await loadArtist()
            }
    }

    @ViewBuilder
    private var content: some View {
        switch loadState {
        case .loading, .loaded, .unavailable, .structureMismatch, .failed:
            artistContent
        }
    }

    private var artistContent: some View {
        let artist = loadedArtist
        let coverURL = artist?.thumbnailURL ?? thumbnailURL
        let displayName = artist?.name ?? name

        return ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .top, spacing: 20) {
                    CachedImage(
                        url: coverURL,
                        size: 200,
                        cornerRadius: 8
                    )

                    VStack(alignment: .leading, spacing: 6) {
                        Text(displayName)
                            .font(.headline)
                            .lineLimit(2)

                        if let listeners = artist?.monthlyListeners, !listeners.isEmpty {
                            Text(listeners)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        if let description = artist?.description, !description.isEmpty {
                            Text(description)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(4)
                        }

                        Button(
                            libraryStore.isArtistFollowed(name: displayName, browseId: browseId)
                                ? "Dejar de seguir"
                                : "Seguir"
                        ) {
                            libraryStore.toggleFollow(
                                name: displayName,
                                browseId: browseId,
                                thumbnailURL: coverURL
                            )
                        }
                        .buttonStyle(.bordered)
                        .padding(.top, 4)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Spacer(minLength: 0)
                }

                switch loadState {
                case .loading:
                    StatusMessageView(loading: "Cargando artista…")
                case .structureMismatch:
                    StatusMessageView(
                        info: "No pudimos cargar la información del artista.",
                        actionTitle: "Reintentar"
                    ) { reloadID += 1 }
                case .failed(let error):
                    StatusMessageView(
                        error: error,
                        actionTitle: "Reintentar"
                    ) { reloadID += 1 }
                case .loaded, .unavailable:
                    EmptyView()
                }

                Divider()

                Text("Canciones")
                    .font(.headline)

                if songs.isEmpty {
                    StatusMessageView(info: "No hay canciones de este artista en la biblioteca.")
                        .frame(maxWidth: .infinity, minHeight: 120)
                } else {
                    let likedTrackIDs = Set(libraryStore.likedSongs.map(\.id))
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
    }

    private var loadedArtist: Artist? {
        if case .loaded(let artist) = loadState {
            return artist
        }
        return nil
    }

    @MainActor
    private func loadArtist() async {
        guard let browseId = browseId?.trimmingCharacters(in: .whitespacesAndNewlines),
              !browseId.isEmpty else {
            loadState = .unavailable
            return
        }

        do {
            let json = try await client.browseAlbum(browseId: browseId)
            guard !Task.isCancelled else { return }
            guard let artist = ArtistParser.parse(from: json, browseId: browseId) else {
                loadState = .structureMismatch
                return
            }
            loadState = .loaded(artist)
        } catch is CancellationError {
            return
        } catch let error as MusicphileError {
            guard !Task.isCancelled else { return }
            loadState = .failed(error)
        } catch {
            guard !Task.isCancelled else { return }
            loadState = .failed(MusicphileError(from: error))
        }
    }
}
