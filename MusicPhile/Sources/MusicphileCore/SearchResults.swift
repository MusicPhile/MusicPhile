import Foundation

/// Tipo de resultado de una búsqueda de YouTube Music.
public enum SearchItemKind: String, Sendable, CaseIterable {
    case song
    case album
    case playlist
    case artist
}

/// Filtro de búsqueda de YouTube Music.
///
/// Los valores de `params` son reales: se observaron en el `chipCloudRenderer`
/// del header de la respuesta de `/search` (`Fixtures/search.json`, consulta
/// «daft punk») y se reverificaron el 26/12/2026 con una búsqueda real de
/// «michael jackson»: los params del fixture filtraron correctamente los
/// resultados de otra consulta. El sufijo de los params varía por consulta,
/// pero el filtro sigue funcionando; ver docs/innertube.md.
public enum SearchFilter: String, Sendable, CaseIterable {
    case all
    case songs
    case albums
    case playlists

    /// Parámetros que envía YouTube Music para filtrar la búsqueda.
    /// `nil` equivale a la búsqueda completa («Todo»).
    public var params: String? {
        switch self {
        case .all:
            return nil
        case .songs:
            // Chip «Canciones» del fixture search.json.
            return "EgWKAQIIAWoSEAUQAxAOEAkQChAEEBAQFRAR"
        case .albums:
            // Chip «Álbumes» del fixture search.json.
            return "EgWKAQIYAWoSEAUQAxAOEAkQChAEEBAQFRAR"
        case .playlists:
            // Chip «Listas de reproducción destacadas» del fixture search.json.
            // Es el equivalente web del filtro «Playlists» de la app.
            return "EgeKAQQoADgBahIQBRADEA4QCRAKEAQQEBAVEBE%3D"
        }
    }
}

/// Un resultado de búsqueda con su tipo.
///
/// - Canciones: `id` es el `videoId`; se proyecta a `Track` para reproducir.
/// - Álbumes: `id` y `browseId` son el browseId «MPREb_...» propio de cada
///   álbum; si la respuesta no trae browseId, `browseId` es `nil` y la interfaz
///   debe mostrarlo como texto sin navegación.
/// - Playlists: `id` es el browseId «VL...» cuando existe.
/// - Artistas: `id` y `browseId` son el browseId del canal (`UC...`). Si la
///   respuesta no trae `browseId`, el item se descarta y se cuenta en `skipped`.
public struct SearchItem: Sendable, Identifiable {
    public let id: String
    public let kind: SearchItemKind
    public let title: String
    public let artist: String
    public let thumbnailURL: URL?
    /// browseId propio (álbumes, artistas y, cuando la respuesta lo trae, playlists).
    public let browseId: String?

    public init(
        id: String,
        kind: SearchItemKind,
        title: String,
        artist: String,
        thumbnailURL: URL?,
        browseId: String? = nil
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.artist = artist
        self.thumbnailURL = thumbnailURL
        self.browseId = browseId
    }

    /// Proyección como pista para la cola de reproducción.
    public var track: Track {
        Track(id: id, title: title, artist: artist, thumbnailURL: thumbnailURL)
    }
}