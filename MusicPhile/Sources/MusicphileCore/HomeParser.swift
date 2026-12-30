import Foundation

/// Parser de la respuesta `/browse` de Inicio (perfil WEB_REMIX).
///
/// Ruta verificada en `Fixtures/home.json`:
/// `contents.singleColumnBrowseResultsRenderer.tabs[0].tabRenderer.content
///  .sectionListRenderer.contents[]`
///
/// Cambios respecto a la versión anterior:
/// 1. `parseAll(from:)` devuelve **todas** las secciones. Antes solo se leía la primera,
///    y si era «Mixes de canciones» se devolvía `nil` y el inicio quedaba vacío.
/// 2. Los mixes se omiten por título. Se descarta la sección completa.
/// 3. Una sección con título desconocido usa `.other`, no `.mixesDeCanciones`.
/// 4. Un item sin título o sin identificador se omite. No se devuelve con id vacío.
/// 5. `parse(from:)` se conserva para quien espere una sola sección.
public enum HomeParser {

    /// Títulos de sección que no se muestran (no reproducibles desde InnerTube,
    /// ver docs/innertube.md).
    private static let excludedTitles: Set<String> = ["Mixes de canciones"]

    /// Todas las secciones de Inicio, en el mismo orden que la respuesta.
    public static func parseAll(from json: [String: Any]) -> [HomeSection] {
        let sections = dig(json, [
            "contents", "singleColumnBrowseResultsRenderer", "tabs", 0, "tabRenderer",
            "content", "sectionListRenderer", "contents"
        ]) as? [[String: Any]] ?? []

        var result: [HomeSection] = []
        for section in sections {
            // Solo los carruseles. El bloque de onboarding (`musicTastebuilderShelfRenderer`)
            // no es contenido de Inicio y se ignora.
            guard let carousel = section["musicCarouselShelfRenderer"] as? [String: Any],
                  let title = carouselTitle(carousel),
                  !excludedTitles.contains(title) else { continue }

            let rows = carousel["contents"] as? [[String: Any]] ?? []
            let items = rows.compactMap { parseCarouselItem($0) }

            // Títulos conocidos reciben su identificador; el resto va a `.other`.
            let id = HomeSectionID.allCases.first { $0.title == title } ?? .other
            result.append(HomeSection(id: id, title: title, items: items))
        }
        return result
    }

    /// Compatibilidad: la primera sección que tenga contenido.
    public static func parse(from json: [String: Any]) -> HomeSection? {
        parseAll(from: json).first { !$0.items.isEmpty }
    }

    // MARK: - Sección

    /// Título de un carrusel: `header.musicCarouselShelfBasicHeaderRenderer.title`.
    private static func carouselTitle(_ carousel: [String: Any]) -> String? {
        runText(dig(carousel, [
            "header", "musicCarouselShelfBasicHeaderRenderer", "title"
        ]))
    }

    // MARK: - Items

    /// Convierte un item de carrusel. Acepta dos formas:
    /// - `musicTwoRowItemRenderer`: tarjetas (álbumes, playlists, canciones destacadas).
    /// - `musicResponsiveListItemRenderer`: filas con columnas.
    private static func parseCarouselItem(_ wrapper: [String: Any]) -> CarouselItem? {
        if let twoRow = wrapper["musicTwoRowItemRenderer"] as? [String: Any] {
            return makeItem(
                title: runText(twoRow["title"]),
                subtitle: runText(twoRow["subtitle"]),
                thumbnailURL: bestThumbnailURL(dig(twoRow, [
                    "thumbnailRenderer", "musicThumbnailRenderer", "thumbnail", "thumbnails"
                ])),
                browseId: dig(twoRow, ["navigationEndpoint", "browseEndpoint", "browseId"]) as? String,
                videoId: dig(twoRow, ["navigationEndpoint", "watchEndpoint", "videoId"]) as? String
            )
        }

        if let row = wrapper["musicResponsiveListItemRenderer"] as? [String: Any] {
            return makeItem(
                title: runText(dig(row, [
                    "flexColumns", 0, "musicResponsiveListItemFlexColumnRenderer", "text"
                ])),
                subtitle: runText(dig(row, [
                    "flexColumns", 1, "musicResponsiveListItemFlexColumnRenderer", "text"
                ])),
                thumbnailURL: bestThumbnailURL(dig(row, [
                    "thumbnail", "musicThumbnailRenderer", "thumbnail", "thumbnails"
                ])),
                // Este playlistId es el del overlay de reproducción (sin prefijo VL).
                browseId: dig(row, [
                    "overlay", "musicItemThumbnailOverlayRenderer", "content",
                    "musicPlayButtonRenderer", "playNavigationEndpoint",
                    "watchEndpoint", "playlistId"
                ]) as? String,
                videoId: dig(row, ["playlistItemData", "videoId"]) as? String
            )
        }

        return nil
    }

    /// Arma el `CarouselItem`. Devuelve `nil` si falta el título o el identificador.
    private static func makeItem(
        title: String?,
        subtitle: String?,
        thumbnailURL: URL?,
        browseId: String?,
        videoId: String?
    ) -> CarouselItem? {
        guard let title, !title.isEmpty else { return nil }

        // Prioridad del identificador: videoId, después browseId.
        let id = (videoId ?? browseId ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !id.isEmpty else { return nil }

        return CarouselItem(
            id: id,
            title: title,
            subtitle: subtitle,
            thumbnailURL: thumbnailURL,
            type: itemType(browseId: browseId, videoId: videoId),
            browseId: browseId
        )
    }

    /// Tipo del item según su identificador.
    /// - `MPREb_` → álbum. `VL`, `RD`, `OLAK` → playlist. Solo videoId → canción.
    private static func itemType(browseId: String?, videoId: String?) -> ItemType {
        if let browseId {
            if browseId.hasPrefix("MPREb_") { return .album }
            if browseId.hasPrefix("VL") || browseId.hasPrefix("RD") || browseId.hasPrefix("OLAK") {
                return .playlist
            }
        }
        return videoId != nil ? .track : .playlist
    }

    // MARK: - Utilidades

    /// Texto del primer run de un objeto `{"runs": [...]}`. `nil` si no existe o está vacío.
    private static func runText(_ object: Any?) -> String? {
        guard let runs = (object as? [String: Any])?["runs"] as? [[String: Any]],
              let text = runs.first?["text"] as? String else { return nil }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// Miniatura de mayor área.
    private static func bestThumbnailURL(_ value: Any?) -> URL? {
        let thumbnails = value as? [[String: Any]] ?? []
        let best = thumbnails.max {
            intValue($0["width"]) * intValue($0["height"])
                < intValue($1["width"]) * intValue($1["height"])
        }
        return (best?["url"] as? String).flatMap(URL.init(string:))
    }
}
