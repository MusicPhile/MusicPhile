import SwiftUI
import MusicphileCore

/// Pantalla de detalle de un álbum cargado con `/browse` + `AlbumParser`.
///
/// Sólo se conserva el `Album` ya parseado (título, artista, año y pistas);
/// la respuesta cruda se libera al terminar la carga. La carga se cancela
/// con `.task(id:)` si la vista desaparece antes de terminar.
struct AlbumDetailView: View {
    let client: InnerTubeClient
    @ObservedObject var playback: PlaybackService
    @ObservedObject var libraryStore: LibraryStore
    let albumBrowseId: String
    let onLoad: ((Album) -> Void)?

    @State private var loadState: LoadState = .loading
    @State private var reloadID = 0

    init(
        client: InnerTubeClient,
        playback: PlaybackService,
        libraryStore: LibraryStore,
        albumBrowseId: String,
        onLoad: ((Album) -> Void)? = nil
    ) {
        self.client = client
        self.playback = playback
        self.libraryStore = libraryStore
        self.albumBrowseId = albumBrowseId
        self.onLoad = onLoad
    }

    private enum LoadState {
        case loading
        case loaded(Album)
        /// `AlbumParser` devolvió `nil`: la estructura no coincide.
        case structureMismatch
        /// El álbum se cargó pero no tiene pistas.
        case noTracks
        case failed(MusicphileError)
    }

    /// Fase simplificada solo para animar los cambios de estado.
    /// Se declara aquí para que la vista no dependa de otro archivo.
    private enum LoadPhase: Equatable {
        case loading
        case loaded
        case message
    }

    var body: some View {
        content
            .frame(minWidth: 480, minHeight: 420)
            .animation(.easeOut(duration: 0.25), value: loadPhase)
            .task(id: reloadID) {
                await loadAlbum()
            }
    }

    private var loadPhase: LoadPhase {
        switch loadState {
        case .loading: return .loading
        case .loaded: return .loaded
        case .structureMismatch, .noTracks, .failed: return .message
        }
    }

    @ViewBuilder
    private var content: some View {
        switch loadState {
        case .loading:
            DelayedLoading(message: "Cargando álbum…")
                .transition(.opacity)
        case .failed(let error):
            StatusMessageView(
                error: error,
                actionTitle: "Reintentar"
            ) { reloadID += 1 }
            .transition(.opacity)
        case .structureMismatch:
            StatusMessageView(
                info: "No pudimos cargar este álbum.",
                actionTitle: "Reintentar"
            ) { reloadID += 1 }
            .transition(.opacity)
        case .noTracks:
            StatusMessageView(info: "Este álbum no tiene pistas disponibles.")
                .transition(.opacity)
        case .loaded(let album):
            albumContent(album)
                .transition(.opacity)
        }
    }

    @ViewBuilder
    private func albumContent(_ album: Album) -> some View {
        let tracks = album.tracks ?? []
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .top, spacing: 20) {
                    CachedImage(
                        url: album.thumbnailURL,
                        size: 200,
                        cornerRadius: 8
                    )

                    VStack(alignment: .leading, spacing: 6) {
                        Text(album.title)
                            .font(.headline)
                            .lineLimit(2)

                        Text(album.artist.isEmpty ? "—" : album.artist)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)

                        HStack(spacing: 8) {
                            if let year = album.year, !year.isEmpty {
                                Text(year)
                            }
                            Text("\(album.trackCount ?? tracks.count) pistas")
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)

                        HStack(spacing: 8) {
                            Button("Reproducir álbum") {
                                Task { await playback.play(tracks, startingAt: 0) }
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(tracks.isEmpty)

                            Button(
                                libraryStore.isAlbumSaved(browseId: album.id)
                                    ? "Quitar de biblioteca"
                                    : "Añadir a biblioteca"
                            ) {
                                libraryStore.toggleAlbum(album)
                            }
                            .buttonStyle(.bordered)
                        }
                        .padding(.top, 4)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Spacer(minLength: 0)
                }

                Divider()

                let likedTrackIDs = Set(libraryStore.likedSongs.map(\.id))
                TrackTable(
                    tracks: tracks,
                    albumTitle: album.title,
                    currentTrackID: playback.nowPlaying?.id,
                    currentDuration: playback.duration,
                    onPlay: { index, _ in
                        guard tracks.indices.contains(index) else { return }
                        Task { await playback.play(tracks, startingAt: index) }
                    },
                    likedTrackIDs: likedTrackIDs,
                    onToggleLike: { track in
                        libraryStore.toggleLike(track, albumTitle: album.title)
                    }
                )
            }
            .padding(24)
        }
    }

    /// Carga el álbum y lo parsea. La respuesta cruda sólo vive dentro de
    /// esta función; después de parsear se libera (no se guarda en estado).
    @MainActor
    private func loadAlbum() async {
        loadState = .loading
        do {
            let json = try await client.browseAlbum(browseId: albumBrowseId)
            guard !Task.isCancelled else { return }

            // El parser necesita el identificador del álbum que se pidió, porque
            // la respuesta no lo trae. Así `Album.id` nunca queda vacío y el
            // álbum puede guardarse y abrirse después desde la biblioteca.
            guard let album = AlbumParser.parse(from: json, browseId: albumBrowseId) else {
                loadState = .structureMismatch
                return
            }

            // `AlbumParser` pone `tracks` en nil cuando el álbum no tiene pistas.
            guard let tracks = album.tracks, !tracks.isEmpty else {
                loadState = .noTracks
                return
            }

            onLoad?(album)
            loadState = .loaded(album)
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
