import Foundation

/// Ruta tipada para abrir el detalle de un álbum.
struct AlbumRoute: Hashable {
    let browseId: String
}

/// Ruta tipada para abrir el detalle de una playlist.
struct PlaylistRoute: Hashable {
    let browseId: String
}

/// Ruta tipada para abrir el detalle de un artista.
struct ArtistRoute: Hashable {
    let name: String
    let browseId: String?
    let thumbnailURL: URL?
}
