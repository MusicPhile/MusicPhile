// MARK: - Modelos del parseo de catálogo (todos Sendable)

import Foundation

/// Álbum con sus datos de cabecera y, si la respuesta los trae, sus pistas.
public struct Album: Sendable, Identifiable {
    public let id: String               // browseId del álbum (MPREb_...)
    public let title: String
    public let artist: String
    public let year: String?
    public let trackCount: Int?
    public let duration: TimeInterval?  // nil hasta tener un conversor probado
    public let thumbnailURL: URL?
    public let tracks: [Track]?

    public init(
        id: String,
        title: String,
        artist: String,
        year: String? = nil,
        trackCount: Int? = nil,
        duration: TimeInterval? = nil,
        thumbnailURL: URL? = nil,
        tracks: [Track]? = nil
    ) {
        self.id = id
        self.title = title
        self.artist = artist
        self.year = year
        self.trackCount = trackCount
        self.duration = duration
        self.thumbnailURL = thumbnailURL
        self.tracks = tracks
    }
}

/// Artista con canciones principales, álbumes y el enlace a su discografía completa.
public struct Artist: Sendable, Identifiable {
    public let id: String               // browseId del canal (UC...)
    public let name: String
    public let description: String?
    public let monthlyListeners: String?
    public let thumbnailURL: URL?
    public let browseId: String?
    public let topSongs: [Track]
    public let albums: [CarouselItem]

    /// Endpoint de la página completa de álbumes (botón «Más» del carrusel).
    /// Es `nil` si la respuesta no lo trae; en ese caso la interfaz no ofrece «Ver todo».
    public let albumsBrowseId: String?
    public let albumsParams: String?

    public init(
        id: String,
        name: String,
        description: String? = nil,
        monthlyListeners: String? = nil,
        thumbnailURL: URL? = nil,
        browseId: String? = nil,
        topSongs: [Track] = [],
        albums: [CarouselItem] = [],
        albumsBrowseId: String? = nil,
        albumsParams: String? = nil
    ) {
        self.id = id
        self.name = name
        self.description = description
        self.monthlyListeners = monthlyListeners
        self.thumbnailURL = thumbnailURL
        self.browseId = browseId
        self.topSongs = topSongs
        self.albums = albums
        self.albumsBrowseId = albumsBrowseId
        self.albumsParams = albumsParams
    }
}

/// Playlist con su identificador, recuento y pistas.
public struct PlaylistSummary: Sendable, Identifiable {
    public let id: String               // playlistId (p. ej. "RDCLAK5...")
    public let title: String
    public let owner: String?
    public let trackCount: Int?
    public let duration: TimeInterval?
    public let thumbnailURL: URL?
    public let browseId: String?
    public let tracks: [Track]

    public init(
        id: String,
        title: String,
        owner: String? = nil,
        trackCount: Int? = nil,
        duration: TimeInterval? = nil,
        thumbnailURL: URL? = nil,
        browseId: String? = nil,
        tracks: [Track] = []
    ) {
        self.id = id
        self.title = title
        self.owner = owner
        self.trackCount = trackCount
        self.duration = duration
        self.thumbnailURL = thumbnailURL
        self.browseId = browseId
        self.tracks = tracks
    }
}

/// Identificador de sección de Inicio. `.other` agrupa cualquier sección con título
/// que la app no conoce, en lugar de etiquetarla como mixes.
public enum HomeSectionID: String, Sendable, CaseIterable {
    case mixesDeCanciones = "mixes_de_canciones"
    case temasRelajantes = "temas_relajantes"
    case onboarding = "tastebuilder"
    case other = "other"

    public var title: String {
        switch self {
        case .mixesDeCanciones: return "Mixes de canciones"
        case .temasRelajantes: return "Temas relajantes"
        case .onboarding: return "Para ti"
        case .other: return ""
        }
    }
}

/// Sección de Inicio con sus elementos.
public struct HomeSection: Sendable {
    public let id: HomeSectionID
    public let title: String
    public let items: [CarouselItem]

    public init(id: HomeSectionID, title: String, items: [CarouselItem]) {
        self.id = id
        self.title = title
        self.items = items
    }
}

/// Elemento de un carrusel o de una lista de álbumes/artistas.
public struct CarouselItem: Sendable, Identifiable {
    public let id: String               // videoId si existe; si no, browseId
    public let title: String
    public let subtitle: String?
    public let thumbnailURL: URL?
    public let type: ItemType
    public let browseId: String?

    public init(
        id: String,
        title: String,
        subtitle: String? = nil,
        thumbnailURL: URL? = nil,
        type: ItemType,
        browseId: String? = nil
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.thumbnailURL = thumbnailURL
        self.type = type
        self.browseId = browseId
    }
}

/// Tipo de elemento de carrusel, según su identificador.
public enum ItemType: String, Sendable {
    case track = "track"
    case playlist = "playlist"
    case album = "album"
}
