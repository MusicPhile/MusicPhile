import SwiftUI
import MusicphileCore

/// Detalle de un artista cargado con `/browse` + `ArtistParser`: cabecera,
/// canciones más escuchadas y carrusel horizontal de álbumes.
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
    @State private var isDescriptionExpanded = false

    private enum LoadState {
        case loading
        case loaded(Artist)
        case empty
        case failed(MusicphileError)
    }

    var body: some View {
        content
            .frame(minWidth: 480, minHeight: 420)
            .animation(.easeOut(duration: 0.25), value: loadPhase)
            .task(id: reloadID) {
                await loadArtist()
            }
    }

    private var loadPhase: LoadPhase {
        switch loadState {
        case .loading: return .loading
        case .loaded: return .loaded
        case .empty, .failed: return .message
        }
    }

    @ViewBuilder
    private var content: some View {
        switch loadState {
        case .loading:
            DelayedLoading(message: "Cargando artista…")
                .transition(.opacity)
        case .empty:
            StatusMessageView(info: "No encontramos información de este artista.")
                .transition(.opacity)
        case .failed(let error):
            StatusMessageView(
                error: error,
                actionTitle: "Reintentar"
            ) { reloadID += 1 }
            .transition(.opacity)
        case .loaded(let artist):
            artistContent(artist)
                .transition(.opacity)
        }
    }

    private func artistContent(_ artist: Artist) -> some View {
        let songs = artist.topSongs
        let baseCoverURL = artist.thumbnailURL ?? thumbnailURL
        let coverURL = headerImageURL(baseCoverURL)
        let likedTrackIDs = Set(libraryStore.likedSongs.map(\.id))

        return ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .top, spacing: 20) {
                    CachedImage(
                        url: coverURL,
                        size: 200,
                        cornerRadius: 8
                    )

                    VStack(alignment: .leading, spacing: 6) {
                        Text(artist.name)
                            .font(.headline)
                            .lineLimit(2)

                        if let listeners = artist.monthlyListeners, !listeners.isEmpty {
                            Text(listeners)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        if let description = artist.description, !description.isEmpty {
                            Text(description)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(isDescriptionExpanded ? nil : 3)

                            Button(isDescriptionExpanded ? "Menos" : "Más") {
                                isDescriptionExpanded.toggle()
                            }
                            .buttonStyle(.plain)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.accentColor)
                        }

                        HStack(spacing: 8) {
                            Button("Reproducir") {
                                guard !songs.isEmpty else { return }
                                Task { await playback.play(songs, startingAt: 0) }
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(songs.isEmpty)

                            Button(
                                libraryStore.isArtistFollowed(name: artist.name, browseId: browseId)
                                    ? "Dejar de seguir"
                                    : "Seguir"
                            ) {
                                libraryStore.toggleFollow(
                                    name: artist.name,
                                    browseId: browseId,
                                    thumbnailURL: baseCoverURL
                                )
                            }
                            .buttonStyle(.bordered)
                        }
                        .padding(.top, 4)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Spacer(minLength: 0)
                }

                Divider()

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

                if !artist.albums.isEmpty {
                    albumsSection(artist.albums)
                }
            }
            .padding(24)
        }
    }

    private func albumsSection(_ albums: [CarouselItem]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Álbumes")
                .font(.headline)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 16) {
                    ForEach(Array(albums.enumerated()), id: \.offset) { _, album in
                        if let browseId = album.browseId {
                            NavigationLink(value: AlbumRoute(browseId: browseId)) {
                                albumCard(album)
                            }
                            .buttonStyle(.plain)
                        } else {
                            albumCard(album)
                        }
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }

    private func albumCard(_ album: CarouselItem) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            CachedImage(
                url: album.thumbnailURL,
                size: 150,
                cornerRadius: 8
            )
            Text(album.title)
                .font(.body)
                .lineLimit(2)
                .frame(width: 150, alignment: .leading)
            if let subtitle = album.subtitle, !subtitle.isEmpty {
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .frame(width: 150, alignment: .leading)
            }
        }
        .frame(width: 150, alignment: .leading)
        .contentShape(Rectangle())
    }

    /// Pide una imagen de 544 × 544 solo a Google (`lh3.googleusercontent.com`)
    /// cuando la URL ya trae un parámetro de tamaño; el resto de URLs no se toca.
    private func headerImageURL(_ url: URL?) -> URL? {
        guard let url else { return nil }
        guard url.host == "lh3.googleusercontent.com" else { return url }

        let string = url.absoluteString
        guard let equalsIndex = string.lastIndex(of: "=") else { return url }
        let suffixStart = string.index(after: equalsIndex)
        guard suffixStart < string.endIndex else { return url }
        let suffix = string[suffixStart...]
        guard let first = suffix.first,
              first == "w" || first == "s",
              suffix.dropFirst().first?.isNumber == true else {
            return url
        }
        let base = string[..<equalsIndex]
        return URL(string: "\(base)=w544-h544-l90-rj")
    }

    @MainActor
    private func loadArtist() async {
        guard let browseId = browseId?.trimmingCharacters(in: .whitespacesAndNewlines),
              !browseId.isEmpty else {
            loadState = .empty
            return
        }

        loadState = .loading
        do {
            let json = try await client.browseAlbum(browseId: browseId)
            guard !Task.isCancelled else { return }
            guard let artist = ArtistParser.parse(from: json, browseId: browseId) else {
                loadState = .empty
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
