import Foundation

/// Parser de la respuesta `/browse` de un álbum (perfil WEB_REMIX).
///
/// Rutas verificadas en `Fixtures/album.json` (ver docs/innertube.md):
/// - Cabecera: `contents.twoColumnBrowseResultsRenderer.tabs[0].tabRenderer.content
///   .sectionListRenderer.contents[0].musicResponsiveHeaderRenderer`
/// - Pistas: `contents.twoColumnBrowseResultsRenderer.secondaryContents
///   .sectionListRenderer.contents[0].musicShelfRenderer.contents[]`
///
/// Cambios respecto a la versión anterior:
/// 1. Se eliminó `import MusicphileCore`. El archivo ya pertenece a ese módulo.
/// 2. `parse(from:browseId:)` recibe el identificador del álbum. La respuesta
///    no lo trae, así que antes `Album.id` quedaba vacío y la biblioteca guardaba
///    álbumes sin `browseId`, que no se podían abrir.
/// 3. Las pistas sin título se omiten. Ya no aparece «Sin título» como dato.
/// 4. Se usan `dig` e `intValue` de JSONPath.swift y los extractores de
///    `SearchParser` (videoId, artista, miniatura). Se eliminaron las copias privadas.
public enum AlbumParser {

    /// - Parameters:
    ///   - json: respuesta completa de `/browse`.
    ///   - browseId: identificador del álbum que se pidió (`MPREb_...`).
    /// - Returns: `nil` si falta la cabecera, el título o el shelf de pistas.
    ///   Una lista de pistas vacía sí es válida.
    public static func parse(from json: [String: Any], browseId: String) -> Album? {
        guard let browseResults = dig(json, ["contents", "twoColumnBrowseResultsRenderer"])
            as? [String: Any] else { return nil }

        // 1. Cabecera: de aquí salen título, artista, año, recuento y portada.
        guard let header = dig(browseResults, [
            "tabs", 0, "tabRenderer", "content",
            "sectionListRenderer", "contents", 0, "musicResponsiveHeaderRenderer"
        ]) as? [String: Any] else { return nil }

        // 2. El título es obligatorio: sin él no hay álbum que mostrar.
        guard let title = runText(header["title"]) else { return nil }

        // 3. Shelf de pistas. Si no existe, la estructura cambió.
        guard let shelf = dig(browseResults, [
            "secondaryContents", "sectionListRenderer", "contents", 0, "musicShelfRenderer"
        ]) as? [String: Any] else { return nil }

        // 4. Pistas. Una fila inválida se descarta sin afectar a las demás.
        let rows = shelf["contents"] as? [[String: Any]] ?? []
        let tracks: [Track] = rows.compactMap { row in
            guard let renderer = row["musicResponsiveListItemRenderer"] as? [String: Any] else {
                return nil
            }
            return parseTrack(from: renderer)
        }

        // 5. Recuento: primero el de la cabecera ("14 canciones"). Si falta,
        //    se usa el número de pistas realmente leídas.
        let count = trackCount(fromSecondSubtitle: header) ?? (tracks.isEmpty ? nil : tracks.count)

        return Album(
            id: browseId,
            title: title,
            artist: runText(header["straplineTextOne"]) ?? "",
            year: year(from: header),
            trackCount: count,
            // La duración viene como texto ("1 hora y 1 minuto"). Se deja en nil
            // hasta que haya un conversor probado.
            duration: nil,
            thumbnailURL: bestThumbnailURL(dig(header, [
                "thumbnail", "musicThumbnailRenderer", "thumbnail", "thumbnails"
            ])),
            tracks: tracks.isEmpty ? nil : tracks
        )
    }

    // MARK: - Pistas

    /// Convierte una fila de pista. Devuelve `nil` si no tiene videoId o título.
    private static func parseTrack(from renderer: [String: Any]) -> Track? {
        // videoId: misma lógica que la búsqueda (playlistItemData, overlay, watchEndpoint).
        guard let videoId = SearchParser.extractVideoId(from: renderer), !videoId.isEmpty else {
            return nil
        }

        // Título: primer texto no vacío de la primera columna. Sin título, la pista se omite.
        let titleRuns = dig(renderer, [
            "flexColumns", 0, "musicResponsiveListItemFlexColumnRenderer", "text", "runs"
        ]) as? [[String: Any]] ?? []
        let title = titleRuns
            .compactMap { ($0["text"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty }
        guard let title else { return nil }

        return Track(
            id: videoId,
            title: title,
            // En un álbum el artista suele ser el mismo; si la fila no lo trae, queda vacío.
            artist: SearchParser.extractArtist(from: renderer),
            thumbnailURL: SearchParser.extractThumbnailURL(from: renderer)
        )
    }

    // MARK: - Cabecera

    /// Texto del primer run de un objeto con forma `{"runs": [{"text": ...}]}`.
    /// Devuelve `nil` si no existe o está vacío.
    private static func runText(_ object: Any?) -> String? {
        guard let runs = (object as? [String: Any])?["runs"] as? [[String: Any]],
              let text = runs.first?["text"] as? String else { return nil }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// Año: el primer texto de `subtitle.runs` con exactamente 4 dígitos entre 1900 y 2100.
    /// No se usa `runs[0]` porque ahí está el tipo ("Álbum").
    private static func year(from header: [String: Any]) -> String? {
        let runs = dig(header, ["subtitle", "runs"]) as? [[String: Any]] ?? []
        for run in runs {
            guard let text = (run["text"] as? String)?.trimmingCharacters(in: .whitespaces),
                  text.count == 4,
                  let value = Int(text),
                  (1900...2100).contains(value) else { continue }
            return text
        }
        return nil
    }

    /// Recuento desde `secondSubtitle.runs[0].text` ("14 canciones" → 14).
    private static func trackCount(fromSecondSubtitle header: [String: Any]) -> Int? {
        guard let text = dig(header, ["secondSubtitle", "runs", 0, "text"]) as? String else {
            return nil
        }
        let digits = text.prefix(while: \.isNumber)
        guard let count = Int(digits), count > 0 else { return nil }
        return count
    }

    /// Miniatura de mayor ancho. Acepta la lista de `thumbnails` tal como viene del JSON.
    private static func bestThumbnailURL(_ value: Any?) -> URL? {
        let thumbnails = value as? [[String: Any]] ?? []
        let best = thumbnails.max { intValue($0["width"]) < intValue($1["width"]) }
        return (best?["url"] as? String).flatMap(URL.init(string:))
    }
}
