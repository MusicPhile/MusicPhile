// MARK: - Models for catalog parsers (all Sendable)

import Foundation

public struct Album: Sendable, Identifiable {
    public let id: String          // browseId del álbum
    public let title: String
    public let artist: String
    public let year: String?
    public let trackCount: Int?
    public let duration: TimeInterval?  // en segundos (desde approxDurationMs)
    public let thumbnailURL: URL?
    public let tracks: [Track]?     // tracks del álbum (opcional)
    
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

public struct Artist: Sendable, Identifiable {
    public let id: String          // browseId del artista (ej. "UC...")
    public let name: String
    public let description: String?
    public let monthlyListeners: String?
    public let thumbnailURL: URL?
    public let browseId: String?    // ID público para navegar
    public let topSongs: [Track]
    public let albums: [CarouselItem]
    
    public init(
        id: String,
        name: String,
        description: String? = nil,
        monthlyListeners: String? = nil,
        thumbnailURL: URL? = nil,
        browseId: String? = nil,
        topSongs: [Track] = [],
        albums: [CarouselItem] = []
    ) {
        self.id = id
        self.name = name
        self.description = description
        self.monthlyListeners = monthlyListeners
        self.thumbnailURL = thumbnailURL
        self.browseId = browseId
        self.topSongs = topSongs
        self.albums = albums
    }
}

public struct PlaylistSummary: Sendable, Identifiable {
    public let id: String          // playlistId (ej. "RDCLAK5...")
    public let title: String
    public let owner: String?
    public let trackCount: Int?
    public let duration: TimeInterval?  // en segundos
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

public enum HomeSectionID: String, Sendable, CaseIterable {
    case mixesDeCanciones = "mixes_de_canciones"
    case temasRelajantes = "temas_relajantes"
    case onboarding = "tastebuilder"
    
    public var title: String {
        switch self {
        case .mixesDeCanciones: return "Mixes de canciones"
        case .temasRelajantes: return "Temas relajantes"
        case .onboarding: return "Para ti"
        }
    }
}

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

public struct CarouselItem: Sendable, Identifiable {
    public let id: String          // videoId o browseId dependiendo del tipo
    public let title: String
    public let subtitle: String?   // artista, año, o descripción extra
    public let thumbnailURL: URL?
    public let type: ItemType      // track, playlist, album
    public let browseId: String?   // ID para navegar al contenido completo
    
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

public enum ItemType: String, Sendable {
    case track = "track"
    case playlist = "playlist"
    case album = "album"
}