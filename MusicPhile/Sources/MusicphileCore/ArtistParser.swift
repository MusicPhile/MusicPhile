import Foundation

/// Parser de la respuesta `/browse` de un artista (perfil WEB_REMIX).
///
/// Rutas verificadas en `Fixtures/artist.json`:
/// - Cabecera: `header.musicImmersiveHeaderRenderer` (nombre, descripción, oyentes, miniatura).
/// - Lista principal: `contents.singleColumnBrowseResultsRenderer.tabs[0].tabRenderer
///   .content.sectionListRenderer.contents[]`.
///   - El primer elemento es el shelf de canciones (`musicShelfRenderer`).
///   - Los carruseles de álbumes son `musicCarouselShelfRenderer`.
///
/// Cambios respecto a la versión anterior:
/// 1. Se lee el endpoint «Más» del carrusel de álbumes (`moreContentButton`),
///    documentado en docs/innertube.md. Así la página puede abrir la discografía completa.
/// 2. El carrusel de álbumes se elige por título («Álbumes») y, si no existe, por contenido.
/// 3. Se reutiliza `SearchParser.parseItem` para las canciones, en lugar de copiar la lógica.
/// 4. El `browseId` del artista lo recibe el parser del caller, porque no aparece en la cabecera.
public enum ArtistParser {

    /// Endpoint de la discografía completa: identificador y parámetros.
    private typealias MoreEndpoint = (browseId: String, params: String?)

    /// - Parameters:
    ///   - json: respuesta completa de `/browse`.
    ///   - browseId: identificador del canal del artista (`UC...`) que se pidió.
    /// - Returns: `nil` solo si falta el nombre en la cabecera.
    public static func parse(from json: [String: Any], browseId: String) -> Artist? {
        // 1. Cabecera: el nombre es obligatorio.
        let header = dig(json, ["header", "musicImmersiveHeaderRenderer"]) as? [String: Any] ?? [:]
        guard let name = runText(header["title"]) else { return nil }

        // 2. Secciones de la lista principal.
        let sections = dig(json, [
            "contents", "singleColumnBrowseResultsRenderer", "tabs", 0, "tabRenderer",
            "content", "sectionListRenderer", "contents"
        ]) as? [[String: Any]] ?? []

        // 3. Canciones principales (primer shelf de la lista).
        let topSongs = topSongs(in: sections)

        // 4. Álbumes y enlace a la discografía completa.
        let albums = albumCarousel(in: sections)

        return Artist(
            id: browseId,
            name: name,
            description: runText(header["description"]),
            monthlyListeners: runText(header["monthlyListenerCount"]),
            thumbnailURL: bestThumbnailURL(dig(header, [
                "thumbnail", "musicThumbnailRenderer", "thumbnail", "thumbnails"
            ])),
            browseId: browseId,
            topSongs: topSongs,
            albums: albums.items,
            albumsBrowseId: albums.more?.browseId,
            albumsParams: albums.more?.params
        )
    }

    // MARK: - Canciones principales

    /// Lee las filas del primer `musicShelfRenderer` de la lista principal.
    /// Usa `SearchParser.parseItem`, que ya sabe leer videoId, título, artista y miniatura.
    private static func topSongs(in sections: [[String: Any]]) -> [Track] {
        guard let shelf = sections.first?["musicShelfRenderer"] as? [String: Any] else {
            return []
        }
        let rows = shelf["contents"] as? [[String: Any]] ?? []
        return rows.compactMap { row in
            guard let renderer = row["musicResponsiveListItemRenderer"] as? [String: Any] else {
                return nil
            }
            return SearchParser.parseItem(renderer)
        }
    }

    // MARK: - Álbumes

    /// Busca el carrusel de álbumes entre las secciones.
    ///
    /// Regla de elección:
    /// - Preferir el carrusel titulado «Álbumes» (o «Albums»).
    /// - Si no existe, usar el primer carrusel que tenga álbumes reconocibles.
    /// Devuelve los álbumes y, si el carrusel lo trae, el endpoint de la discografía completa.
    private static func albumCarousel(
        in sections: [[String: Any]]
    ) -> (items: [CarouselItem], more: MoreEndpoint?) {
        var fallback: (items: [CarouselItem], more: MoreEndpoint?)?

        for section in sections {
            guard let carousel = section["musicCarouselShelfRenderer"] as? [String: Any] else {
                continue
            }

            // Solo se consideran los items que son álbumes (MPREb_...).
            let rows = carousel["contents"] as? [[String: Any]] ?? []
            var items: [CarouselItem] = []
            for row in rows {
                if let renderer = row["musicTwoRowItemRenderer"] as? [String: Any],
                   let item = parseAlbumItem(renderer) {
                    items.append(item)
                }
            }
            guard !items.isEmpty else { continue }

            let candidate = (items: items, more: moreEndpoint(in: carousel))
            if isAlbumsTitle(carouselTitle(carousel)) {
                return candidate
            }
            if fallback == nil {
                fallback = candidate
            }
        }

        if let fallback {
            return fallback
        }
        return (items: [], more: nil)
    }

    /// Convierte un `musicTwoRowItemRenderer` en un álbum. Devuelve `nil` si no es álbum.
    private static func parseAlbumItem(_ renderer: [String: Any]) -> CarouselItem? {
        // El tipo se identifica por el browseId (MPREb_...) o por el pageType del endpoint.
        let browse = dig(renderer, ["navigationEndpoint", "browseEndpoint"]) as? [String: Any] ?? [:]
        guard let browseId = (browse["browseId"] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
              !browseId.isEmpty else { return nil }

        let pageType = ((dig(browse, [
            "browseEndpointContextSupportedConfigs",
            "browseEndpointContextMusicConfig", "pageType"
        ]) as? String) ?? "").uppercased()
        guard browseId.hasPrefix("MPREb_") || pageType.contains("ALBUM") else { return nil }

        // Sin título no se muestra el álbum.
        guard let title = runText(renderer["title"]) else { return nil }

        // Subtítulo: texto de todos los runs (por ejemplo, "2001 • Álbum").
        let subtitleRuns = dig(renderer, ["subtitle", "runs"]) as? [[String: Any]] ?? []
        let subtitle = subtitleRuns
            .compactMap { $0["text"] as? String }
            .joined()
            .trimmingCharacters(in: .whitespacesAndNewlines)

        return CarouselItem(
            id: browseId,
            title: title,
            subtitle: subtitle.isEmpty ? nil : subtitle,
            thumbnailURL: bestThumbnailURL(dig(renderer, [
                "thumbnailRenderer", "musicThumbnailRenderer", "thumbnail", "thumbnails"
            ])),
            type: .album,
            browseId: browseId
        )
    }

    /// Endpoint «Más» del carrusel (`moreContentButton`). Documentado en docs/innertube.md.
    /// Devuelve `nil` si el carrusel no trae enlace a la página completa.
    private static func moreEndpoint(in carousel: [String: Any]) -> MoreEndpoint? {
        guard let browse = dig(carousel, [
            "header", "musicCarouselShelfBasicHeaderRenderer", "moreContentButton",
            "buttonRenderer", "navigationEndpoint", "browseEndpoint"
        ]) as? [String: Any],
              let browseId = browse["browseId"] as? String,
              !browseId.isEmpty else { return nil }
        return (browseId: browseId, params: browse["params"] as? String)
    }

    /// Título del carrusel (`header.musicCarouselShelfBasicHeaderRenderer.title`).
    private static func carouselTitle(_ carousel: [String: Any]) -> String? {
        runText(dig(carousel, [
            "header", "musicCarouselShelfBasicHeaderRenderer", "title"
        ]))
    }

    /// Reconoce el título de la sección de álbumes, sin importar mayúsculas ni acentos.
    private static func isAlbumsTitle(_ title: String?) -> Bool {
        guard let title else { return false }
        let key = title.folding(
            options: [.caseInsensitive, .diacriticInsensitive],
            locale: Locale(identifier: "es")
        )
        return key == "albumes" || key == "albums"
    }

    // MARK: - Utilidades

    /// Texto del primer run de un objeto con forma `{"runs": [{"text": ...}]}`.
    private static func runText(_ object: Any?) -> String? {
        guard let runs = (object as? [String: Any])?["runs"] as? [[String: Any]],
              let text = runs.first?["text"] as? String else { return nil }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// Miniatura de mayor área (ancho × alto).
    private static func bestThumbnailURL(_ value: Any?) -> URL? {
        let thumbnails = value as? [[String: Any]] ?? []
        let best = thumbnails.max {
            intValue($0["width"]) * intValue($0["height"])
                < intValue($1["width"]) * intValue($1["height"])
        }
        return (best?["url"] as? String).flatMap(URL.init(string:))
    }
}
