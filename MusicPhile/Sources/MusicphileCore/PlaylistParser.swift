import Foundation

/// Parser para respuestas de `/browse` de playlists (perfil `WEB_REMIX`).
///
/// Rutas verificadas contra `Fixtures/playlist.json`:
/// - Shelf: `contents.twoColumnBrowseResultsRenderer.secondaryContents.sectionListRenderer.contents[0].musicPlaylistShelfRenderer`
/// - Cabecera: `contents.twoColumnBrowseResultsRenderer.tabs[0].tabRenderer.content.sectionListRenderer.contents[0].musicResponsiveHeaderRenderer`
public enum PlaylistParser {
    /// Intenta parsear un diccionario JSON de respuesta de playlist.
    /// - Parameter json: El objeto JSON completo de la respuesta `/browse`.
    /// - Returns: Un `PlaylistSummary` con los datos extraídos. Se devuelve `nil`
    ///   solo si falta el título; el resto de datos son opcionales.
    public static func parse(from json: [String: Any]) -> PlaylistSummary? {
        let contents = json["contents"] as? [String: Any]

        // TODO: paginación de playlist
        // Shelf de pistas (playlistId + contents con las pistas).
        let shelf = contents.flatMap {
            dig($0, [
                "twoColumnBrowseResultsRenderer", "secondaryContents",
                "sectionListRenderer", "contents", 0, "musicPlaylistShelfRenderer"
            ]) as? [String: Any]
        }

        // Cabecera (título, recuento, duración, miniatura y propietario).
        let header = contents.flatMap {
            dig($0, [
                "twoColumnBrowseResultsRenderer", "tabs", 0, "tabRenderer", "content",
                "sectionListRenderer", "contents", 0, "musicResponsiveHeaderRenderer"
            ]) as? [String: Any]
        }

        // Título: cabecera; si falta, `title.runs[0].text` del shelf (mismo nivel,
        // sin búsquedas recursivas). Nil solo si el título no existe.
        guard let title = sameLevelTitle(from: header) ?? sameLevelTitle(from: shelf),
              !title.isEmpty else { return nil }

        // Recuento de pistas: número de items del shelf. Si la lista no aparece,
        // se lee del texto de la cabecera (p. ej. "25 canciones").
        let shelfContents = shelf.flatMap { $0["contents"] as? [[String: Any]] } ?? []
        let tracks = shelfContents.compactMap { wrapper -> Track? in
            guard let renderer = wrapper["musicResponsiveListItemRenderer"] as? [String: Any] else {
                return nil
            }
            return SearchParser.parseItem(renderer)
        }
        let trackCount = shelfContents.isEmpty
            ? trackCountFromHeaderText(header)
            : shelfContents.count

        let browseId = shelf?["playlistId"] as? String

        return PlaylistSummary(
            id: browseId ?? "",
            title: title,
            owner: extractOwner(from: header),
            trackCount: trackCount,
            duration: extractDuration(from: header),
            thumbnailURL: extractThumbnail(from: header),
            browseId: browseId,
            tracks: tracks
        )
    }

    // MARK: - Extracción de datos

    /// Lee `title.runs[0].text` en el nivel del diccionario dado, sin recursión.
    private static func sameLevelTitle(from container: [String: Any]?) -> String? {
        guard let container = container else { return nil }
        let runs = dig(container, ["title", "runs"]) as? [[String: Any]] ?? []
        guard let text = runs.first?["text"] as? String else { return nil }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// Lee el recuento del primer run de `secondSubtitle` (p. ej. "25 canciones").
    private static func trackCountFromHeaderText(_ header: [String: Any]?) -> Int? {
        guard let header = header else { return nil }
        let runs = dig(header, ["secondSubtitle", "runs"]) as? [[String: Any]] ?? []
        guard let text = runs.first?["text"] as? String else { return nil }
        let digits = text.prefix(while: \.isNumber)
        return Int(digits)
    }

    /// Duración desde `secondSubtitle` (p. ej. "25 canciones • 1 hora y 49 minutos").
    /// La duración es el tramo posterior al separador "•" si existe.
    private static func extractDuration(from header: [String: Any]?) -> TimeInterval? {
        guard let header = header else { return nil }
        let runs = dig(header, ["secondSubtitle", "runs"]) as? [[String: Any]] ?? []
        let joined = runs.compactMap { $0["text"] as? String }.joined(separator: " ")
        let durationPart = joined.components(separatedBy: "•").last?
            .trimmingCharacters(in: .whitespaces) ?? joined

        var hours = 0
        var minutes = 0
        for segment in durationPart.components(separatedBy: " y ") {
            let words = segment.trimmingCharacters(in: .whitespaces)
                .components(separatedBy: " ")
            guard let first = words.first, let value = Int(first) else { continue }
            if segment.contains("hora") {
                hours = value
            } else if segment.contains("minuto") {
                minutes = value
            }
        }
        let total = TimeInterval(hours * 3600 + minutes * 60)
        return total > 0 ? total : nil
    }

    private static func extractOwner(from header: [String: Any]?) -> String? {
        guard let header = header else { return nil }
        let owner = dig(header, ["facepile", "avatarStackViewModel", "text", "content"]) as? String
        return owner?.isEmpty == false ? owner : nil
    }

    private static func extractThumbnail(from header: [String: Any]?) -> URL? {
        guard let header = header else { return nil }
        let thumbnails = dig(header, [
            "thumbnail", "musicThumbnailRenderer", "thumbnail", "thumbnails"
        ]) as? [[String: Any]] ?? []
        return bestThumbnailURL(from: thumbnails)
    }

    // MARK: - Utilidades

    /// Selecciona la miniatura de mayor resolución de una lista de thumbnails.
    private static func bestThumbnailURL(from thumbnails: [[String: Any]]) -> URL? {
        let best = thumbnails.max { lhs, rhs in
            let lhsArea = intValue(lhs["width"]) * intValue(lhs["height"])
            let rhsArea = intValue(rhs["width"]) * intValue(rhs["height"])
            return lhsArea < rhsArea
        }
        guard let urlString = best?["url"] as? String else { return nil }
        return URL(string: urlString)
    }

    private static func intValue(_ value: Any?) -> Int {
        if let int = value as? Int { return int }
        if let number = value as? NSNumber { return number.intValue }
        if let double = value as? Double { return Int(double) }
        if let string = value as? String, let int = Int(string) { return int }
        return 0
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