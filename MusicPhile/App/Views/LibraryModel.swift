import Foundation
import Observation
import MusicphileCore

/// Estado de carga de la pantalla de inicio.
enum HomeLoadState {
    case idle
    case loading
    case loaded
    case failed(MusicphileError)
}

/// Proyecciones de vista para la biblioteca local. No sustituyen a los modelos
/// del núcleo: agrupan lo que ya devolvieron búsqueda, inicio y álbumes.
struct SongItem: Identifiable, Hashable {
    let id: String
    let track: Track
    let albumTitle: String?

    init(track: Track, albumTitle: String? = nil) {
        self.id = track.id
        self.track = track
        self.albumTitle = albumTitle
    }
}

struct AlbumItem: Identifiable, Hashable {
    let id: String
    let browseId: String?
    let title: String
    let artist: String
    let thumbnailURL: URL?
}

struct ArtistItem: Identifiable, Hashable {
    let id: String
    let name: String
    let browseId: String?
    let thumbnailURL: URL?
}

struct PlaylistItem: Identifiable, Hashable {
    let id: String
    let browseId: String?
    let title: String
    let subtitle: String
    let thumbnailURL: URL?
}

/// Rutas de navegación tipadas para los detalles que no usan el `browseId` de
/// álbum como valor de `NavigationLink`.
struct PlaylistRoute: Hashable {
    let browseId: String
}

struct ArtistRoute: Hashable {
    let name: String
    let browseId: String?
    let thumbnailURL: URL?
}

/// Agrega el catálogo visible de la interfaz sin tocar red, parsers ni cola.
/// Las peticiones se hacen una sola vez con los métodos públicos existentes.
@MainActor
@Observable
final class LibraryModel {
    private(set) var homeState: HomeLoadState = .idle
    private(set) var homeSections: [HomeSection] = []
    private(set) var songs: [SongItem] = []
    private(set) var albums: [AlbumItem] = []
    private(set) var artists: [ArtistItem] = []
    private(set) var playlists: [PlaylistItem] = []
    private(set) var isLoadingStarterCatalog = false

    private var didLoadHome = false
    private var didLoadStarterCatalog = false

    var isLoadingCatalog: Bool {
        if isLoadingStarterCatalog { return true }
        switch homeState {
        case .idle, .loading:
            return true
        case .loaded, .failed:
            return false
        }
    }

    func loadHomeIfNeeded(client: InnerTubeClient) async {
        guard !didLoadHome else { return }
        didLoadHome = true
        homeState = .loading
        do {
            let json = try await client.browseAlbum(browseId: "FEmusic_home")
            guard !Task.isCancelled else {
                didLoadHome = false
                return
            }
            let sections = Self.parseHomeSections(from: json)
            guard !sections.isEmpty else {
                homeState = .failed(.unexpectedResponse)
                return
            }
            homeSections = sections
            for section in sections {
                ingest(section: section)
            }
            homeState = .loaded
        } catch is CancellationError {
            didLoadHome = false
        } catch let error as MusicphileError {
            guard !Task.isCancelled else {
                didLoadHome = false
                return
            }
            homeState = .failed(error)
        } catch {
            guard !Task.isCancelled else {
                didLoadHome = false
                return
            }
            homeState = .failed(MusicphileError(from: error))
        }
    }

    func reloadHome(client: InnerTubeClient) async {
        didLoadHome = false
        await loadHomeIfNeeded(client: client)
    }

    /// Llena las secciones de Biblioteca con una búsqueda inicial única.
    func loadStarterCatalogIfNeeded(client: InnerTubeClient, query: String) async {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !didLoadStarterCatalog, !trimmed.isEmpty else { return }
        didLoadStarterCatalog = true
        isLoadingStarterCatalog = true
        defer { isLoadingStarterCatalog = false }
        do {
            let result = try await client.search(trimmed)
            guard !Task.isCancelled else {
                didLoadStarterCatalog = false
                return
            }
            ingest(items: result.items)
        } catch is CancellationError {
            didLoadStarterCatalog = false
        } catch {
            // Los errores de búsqueda se muestran en Buscar; la biblioteca queda vacía.
            didLoadStarterCatalog = false
        }
    }

    // MARK: - Ingesta

    func ingest(items: [SearchItem]) {
        for item in items {
            switch item.kind {
            case .song:
                guard !item.id.isEmpty else { continue }
                upsertSong(SongItem(track: item.track))
            case .album:
                let album = AlbumItem(
                    id: item.browseId ?? item.id,
                    browseId: item.browseId,
                    title: item.title,
                    artist: item.artist,
                    thumbnailURL: item.thumbnailURL
                )
                upsertAlbum(album)
                addArtist(name: item.artist, thumbnailURL: item.thumbnailURL, browseId: nil)
            case .playlist:
                let playlist = PlaylistItem(
                    id: item.browseId ?? item.id,
                    browseId: item.browseId,
                    title: item.title,
                    subtitle: item.artist,
                    thumbnailURL: item.thumbnailURL
                )
                upsertPlaylist(playlist)
            case .artist:
                addArtist(
                    name: item.title,
                    thumbnailURL: item.thumbnailURL,
                    browseId: item.browseId
                )
            }
        }
    }

    func ingest(album: Album) {
        let item = AlbumItem(
            id: album.id.isEmpty ? album.title : album.id,
            browseId: album.id.isEmpty ? nil : album.id,
            title: album.title,
            artist: album.artist,
            thumbnailURL: album.thumbnailURL
        )
        upsertAlbum(item)
        addArtist(name: album.artist, thumbnailURL: album.thumbnailURL, browseId: nil)
        for track in album.tracks ?? [] {
            upsertSong(SongItem(track: track, albumTitle: album.title))
        }
    }

    private func ingest(section: HomeSection) {
        for item in section.items {
            switch item.type {
            case .track:
                guard !item.id.isEmpty, !item.title.isEmpty else { continue }
                let track = Track(
                    id: item.id,
                    title: item.title,
                    artist: item.subtitle ?? "",
                    thumbnailURL: item.thumbnailURL
                )
                upsertSong(SongItem(track: track))
            case .album:
                guard let browseId = item.browseId else { continue }
                upsertAlbum(AlbumItem(
                    id: browseId,
                    browseId: browseId,
                    title: item.title,
                    artist: item.subtitle ?? "",
                    thumbnailURL: item.thumbnailURL
                ))
            case .playlist:
                guard let browseId = item.browseId else { continue }
                upsertPlaylist(PlaylistItem(
                    id: browseId,
                    browseId: browseId,
                    title: item.title,
                    subtitle: item.subtitle ?? "",
                    thumbnailURL: item.thumbnailURL
                ))
            }
        }
    }

    private func upsertSong(_ song: SongItem) {
        if let index = songs.firstIndex(where: { $0.id == song.id }) {
            let existing = songs[index]
            if existing.albumTitle == nil, let albumTitle = song.albumTitle {
                songs[index] = SongItem(track: existing.track, albumTitle: albumTitle)
            }
        } else {
            songs.append(song)
        }
    }

    private func upsertAlbum(_ album: AlbumItem) {
        if let index = albums.firstIndex(where: { $0.id == album.id }) {
            albums[index] = album
        } else {
            albums.append(album)
        }
    }

    private func upsertPlaylist(_ playlist: PlaylistItem) {
        if let index = playlists.firstIndex(where: { $0.id == playlist.id }) {
            playlists[index] = playlist
        } else {
            playlists.append(playlist)
        }
    }

    private func addArtist(name: String, thumbnailURL: URL?, browseId: String?) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != "—" else { return }
        let id = trimmed.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
        if let index = artists.firstIndex(where: { $0.id == id }) {
            let existing = artists[index]
            artists[index] = ArtistItem(
                id: existing.id,
                name: existing.name,
                browseId: existing.browseId ?? browseId,
                thumbnailURL: existing.thumbnailURL ?? thumbnailURL
            )
        } else {
            artists.append(ArtistItem(id: id, name: trimmed, browseId: browseId, thumbnailURL: thumbnailURL))
        }
    }

    // MARK: - Inicio

    /// `HomeParser.parse` devuelve la primera sección de un JSON de inicio. Se
    /// le entrega cada sección por separado para no modificar el parser.
    private static func parseHomeSections(from json: [String: Any]) -> [HomeSection] {
        guard let contents = json["contents"] as? [String: Any],
              let browse = contents["singleColumnBrowseResultsRenderer"] as? [String: Any],
              let tabs = browse["tabs"] as? [[String: Any]],
              let tabRenderer = tabs.first?["tabRenderer"] as? [String: Any],
              let content = tabRenderer["content"] as? [String: Any],
              let sectionList = content["sectionListRenderer"] as? [String: Any],
              let sections = sectionList["contents"] as? [[String: Any]] else {
            return []
        }

        return sections.compactMap { section in
            let wrapped: [String: Any] = [
                "contents": [
                    "singleColumnBrowseResultsRenderer": [
                        "tabs": [
                            [
                                "tabRenderer": [
                                    "content": [
                                        "sectionListRenderer": [
                                            "contents": [section]
                                        ]
                                    ]
                                ]
                            ]
                        ]
                    ]
                ]
            ]
            return HomeParser.parse(from: wrapped)
        }
    }
}
