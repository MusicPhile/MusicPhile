import SwiftUI
import MusicphileCore

/// Detalle de un artista cargado con `/browse` + `ArtistParser`: cabecera,
/// canciones más escuchadas y carrusel horizontal de álbumes.
struct ArtistDetailView: View {
    let client: InnerTubeClient
    @ObservedObject var playback: PlaybackService
    @ObservedObject var libraryStore: LibraryStore
    let name: String
    let browseId: String?
    let thumbnailURL: URL?
    let songs: [Track]

    @State private var loadState: LoadState = .loading
    @State private var reloadID = 0
    @State private var isDescriptionExpanded = false
    /// Endpoint de la página completa de discografía (estante «Álbumes» → «Más»),
    /// extraído de la respuesta `/browse` del artista.
    @State private var albumsBrowseId: String?
    @State private var albumsParams: String?
    /// Navegación a las vistas de "ver todo" del artista.
    @State private var showTopSongs = false
    @State private var showAlbumsPage = false
    /// Canciones del artista leídas directamente del parser (no de la
    /// biblioteca filtrada, que puede estar vacía si no hubo catálogo inicial).
    @State private var artistSongs: [Track] = []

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
            .navigationDestination(isPresented: $showTopSongs) {
                ArtistTopSongsView(
                    client: client,
                    playback: playback,
                    libraryStore: libraryStore,
                    artistName: name,
                    songs: artistSongs
                )
            }
            .navigationDestination(isPresented: $showAlbumsPage) {
                ArtistAlbumsView(
                    client: client,
                    artistName: name,
                    browseId: albumsBrowseId ?? "",
                    params: albumsParams ?? ""
                )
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
                    topSongsSection(likedTrackIDs: likedTrackIDs)
                }

                if !artist.albums.isEmpty {
                    albumsSection(artist.albums)
                }
            }
            .padding(24)
        }
    }

    private func albumsSection(_ albums: [CarouselItem]) -> some View {
        HorizontalShelf(
            title: "Álbumes",
            items: albums,
            onSeeAll: {
                if albumsBrowseId != nil, albumsParams != nil {
                    showAlbumsPage = true
                }
            }
        ) { album in
            if let browseId = album.browseId,
               !browseId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                NavigationLink(value: AlbumRoute(browseId: browseId)) {
                    albumCard(album)
                }
                .buttonStyle(.plain)
                .contentShape(Rectangle())
            } else {
                albumCard(album)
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

    /// Cabecera «Top canciones» con las primeras 5 pistas y enlace a la lista
    /// completa (`ArtistTopSongsView`).
    @ViewBuilder
    private func topSongsSection(likedTrackIDs: Set<String>) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                showTopSongs = true
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("Top canciones")
                        .font(.title2)
                    Image(systemName: "chevron.right")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity, alignment: .leading)

            let visibleSongs = Array(artistSongs.prefix(5))
            TrackTable(
                tracks: visibleSongs,
                currentTrackID: playback.nowPlaying?.id,
                currentDuration: playback.duration,
                onPlay: { index, _ in
                    guard visibleSongs.indices.contains(index) else { return }
                    Task { await playback.play(visibleSongs, startingAt: index) }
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
            // El parser conserva el destino real del botón «Más» en el modelo.
            albumsBrowseId = artist.albumsBrowseId
            albumsParams = artist.albumsParams

            // Compatibilidad con respuestas que el parser no haya reconocido.
            if let endpoint = Self.albumsDiscographyEndpoint(from: json) {
                if albumsBrowseId == nil || albumsBrowseId?.isEmpty == true {
                    albumsBrowseId = endpoint.browseId
                }
                if albumsParams == nil || albumsParams?.isEmpty == true {
                    albumsParams = endpoint.params
                }
            }
            artistSongs = artist.topSongs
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

    // MARK: - Destino de discografía del artista

    /// Extrae el `browseId` y `params` del botón «Más» del estante «Álbumes»
    /// de la respuesta `/browse` del artista. Ese endpoint abre la página
    /// completa de discografía (usado por el enlace «Ver todo»).
    private static func albumsDiscographyEndpoint(from json: [String: Any]) -> (browseId: String, params: String)? {
        guard let contents = json["contents"] as? [String: Any],
            let sections = dig(contents, [
                "singleColumnBrowseResultsRenderer", "tabs", 0, "tabRenderer", "content",
                "sectionListRenderer", "contents"
            ]) as? [[String: Any]] else { return nil }

        for section in sections {
            guard let shelf = section["musicCarouselShelfRenderer"] as? [String: Any],
                let header = shelf["header"] as? [String: Any],
                let basic = header["musicCarouselShelfBasicHeaderRenderer"] as? [String: Any],
                let runs = basic["title"] as? [String: Any],
                let titleRuns = runs["runs"] as? [[String: Any]],
                let title = titleRuns.first?["text"] as? String,
                title.caseInsensitiveCompare("Álbumes") == .orderedSame
                    || title.caseInsensitiveCompare("Albums") == .orderedSame,
                let moreContent = header["moreContentButton"] as? [String: Any],
                let endpoint = dig(moreContent, [
                    "buttonRenderer", "navigationEndpoint", "browseEndpoint"
                ]) as? [String: Any],
                let bid = endpoint["browseId"] as? String, !bid.isEmpty,
                let params = endpoint["params"] as? String, !params.isEmpty else { continue }
            return (bid, params)
        }
        return nil
    }

    private static func dig(_ value: Any?, _ path: [Any]) -> Any? {
        var current = value
        for key in path {
            if let k = key as? String, let dict = current as? [String: Any] {
                current = dict[k]
            } else if let i = key as? Int, let array = current as? [Any], array.indices.contains(i) {
                current = array[i]
            } else {
                return nil
            }
        }
        return current
    }
}
