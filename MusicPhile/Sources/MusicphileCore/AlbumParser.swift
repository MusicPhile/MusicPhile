import Foundation
import MusicphileCore  // para dig, intValue, doubleValue (mismo módulo)

// MARK: - AlbumParser

/// Parser para respuestas de `/browse` de álbumes (perfil `WEB_REMIX`).
public enum AlbumParser {
    /// Intenta parsear un diccionario JSON de respuesta de álbum.
    /// - Parameter json: El objeto JSON completo de la respuesta `/browse`.
    /// - Returns: Un `Album` con los datos extraídos, o `nil` si la estructura no es la esperada.
    public static func parse(from json: [String: Any]) -> Album? {
        // 1. Navegar hasta el resultsRenderer principal
        guard let twoColumn = json["contents"] as? [String: Any],
            let browseResults = twoColumn["twoColumnBrowseResultsRenderer"] as? [String: Any] else { return nil }

        // 2. Cabecera (ruta verificada contra Fixtures/album.json y docs/innertube.md):
        // contents.twoColumnBrowseResultsRenderer.tabs[0].tabRenderer.content
        //   .sectionListRenderer.contents[0].musicResponsiveHeaderRenderer
        guard let header = dig(browseResults, [
            "tabs", 0, "tabRenderer", "content",
            "sectionListRenderer", "contents", 0, "musicResponsiveHeaderRenderer"
        ]) as? [String: Any] else { return nil }

        // Sin título no hay álbum válido: nunca se devuelve "Sin título".
        guard let title = headerRunText(header, key: "title") else { return nil }

        let artist = headerRunText(header, key: "straplineTextOne") ?? ""
        let year = extractAlbumYear(from: header)
        let trackCount = extractAlbumTrackCount(from: header)
        let thumbnailURL = extractAlbumThumbnail(from: header)

        // 3. Pistas: ruta que ya funciona
        // contents.twoColumnBrowseResultsRenderer.secondaryContents.sectionListRenderer
        //   .contents[0].musicShelfRenderer.contents[]
        guard let musicShelf = dig(browseResults, [
            "secondaryContents", "sectionListRenderer", "contents", 0, "musicShelfRenderer"
        ]) as? [String: Any] else { return nil }

        var tracks: [Track] = []
        if let shelfContents = musicShelf["contents"] as? [[String: Any]] {
            for wrapper in shelfContents {
                // Cada elemento del shelf es {musicResponsiveListItemRenderer: {...}};
                // extractTitle/extractArtist esperan el renderer interno, no el envoltorio.
                guard let renderer = wrapper["musicResponsiveListItemRenderer"] as? [String: Any] else {
                    continue
                }
                if let track = parseTrack(from: renderer) {
                    tracks.append(track)
                }
            }
        }

        return Album(
            id: browseId(from: musicShelf) ?? "",
            title: title,
            artist: artist,
            year: year,
            trackCount: trackCount,
            // La duración total viene como texto ("1 hora y 1 minuto") y no se
            // pidió convertirla en esta corrección; se queda en nil.
            duration: nil,
            thumbnailURL: thumbnailURL,
            tracks: tracks.isEmpty ? nil : tracks
        )
    }

    // MARK: - Rutas auxiliares (cabecera)

    /// Texto de `key.runs[0].text` en la cabecera; `nil` si falta o está vacío.
    private static func headerRunText(_ header: [String: Any], key: String) -> String? {
        guard let runs = dig(header, [key, "runs"]) as? [[String: Any]],
            let first = runs.first,
            let text = first["text"] as? String else { return nil }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// Año: primer run de `subtitle.runs` con 4 dígitos entre 1900 y 2100.
    /// `runs[0]` es el tipo ("Álbum"), por eso se barre la lista completa.
    private static func extractAlbumYear(from header: [String: Any]) -> String? {
        let runs = dig(header, ["subtitle", "runs"]) as? [[String: Any]] ?? []
        for run in runs {
            guard let text = run["text"] as? String else { continue }
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard trimmed.range(of: #"^\d{4}$"#, options: .regularExpression) != nil,
                let value = Int(trimmed), (1900...2100).contains(value) else { continue }
            return trimmed
        }
        return nil
    }

    /// Número de pistas desde `secondSubtitle.runs[0].text`
    /// (p. ej. "14 canciones" → 14). Sin dígitos válidos, `nil`.
    private static func extractAlbumTrackCount(from header: [String: Any]) -> Int? {
        guard let text = dig(header, ["secondSubtitle", "runs", 0, "text"]) as? String else {
            return nil
        }
        let digits = text.prefix(while: \.isNumber)
        guard let count = Int(digits), count > 0 else { return nil }
        return count
    }

    /// Portada: thumbnail de mayor `width` dentro de la cabecera.
    private static func extractAlbumThumbnail(from header: [String: Any]) -> URL? {
        let thumbnails = dig(header, [
            "thumbnail", "musicThumbnailRenderer", "thumbnail", "thumbnails"
        ]) as? [[String: Any]] ?? []
        guard !thumbnails.isEmpty else { return nil }
        let best = thumbnails.max { lhs, rhs in
            intValue(lhs["width"]) < intValue(rhs["width"])
        }
        guard let urlString = best?["url"] as? String else { return nil }
        return URL(string: urlString)
    }

    // Helper: extraer browseId de la shelf
    private static func browseId(from shelf: [String: Any]) -> String? {
        dig(shelf, ["navigationEndpoint", "browseEndpoint", "browseId"]) as? String
    }

    // MARK: - Parseo de pistas

    /// Intenta extraer un videoId de un renderer de pista, probando múltiples rutas.
    private static func extractVideoId(from renderer: [String: Any]) -> String? {
        // 1. playlistItemData.videoId
        if let id = dig(renderer, ["playlistItemData", "videoId"]) as? String, !id.isEmpty {
            return id
        }
        // 2. overlay.musicItemThumbnailOverlayRenderer.content.musicPlayButtonRenderer.playNavigationEndpoint.watchEndpoint.videoId
        if let id = dig(renderer, [
            "overlay", "musicItemThumbnailOverlayRenderer", "content",
            "musicPlayButtonRenderer", "playNavigationEndpoint", "watchEndpoint", "videoId"
        ]) as? String, !id.isEmpty {
            return id
        }
        // 3. firstWatchVideoId(in: renderer) - busca cualquier watchEndpoint con videoId
        return firstWatchVideoId(in: renderer)
    }

    private static func parseTrack(from renderer: [String: Any]) -> Track? {
        // Usar la lógica existente de extractVideoId adaptada
        let videoId = extractVideoId(from: renderer)

        guard let videoId = videoId, !videoId.isEmpty else { return nil }

        let title = extractTitle(from: renderer)
        let artist = extractArtist(from: renderer)
        let thumbnailURL = extractThumbnailURL(from: renderer)

        return Track(
            id: videoId,
            title: title,
            artist: artist,
            thumbnailURL: thumbnailURL
        )
    }

    private static func extractTitle(from renderer: [String: Any]) -> String {
        let runs = dig(renderer, [
            "flexColumns", 0, "musicResponsiveListItemFlexColumnRenderer", "text", "runs"
        ]) as? [[String: Any]] ?? []

        for run in runs {
            if let text = (run["text"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
               !text.isEmpty {
                return text
            }
        }
        return "Sin título"
    }

    private static func extractArtist(from renderer: [String: Any]) -> String {
        // En el álbum, el artista suele no venir por pista; usar el de la cabecera
        // Pero intentamos de flexColumns[1]
        let runs = dig(renderer, [
            "flexColumns", 1, "musicResponsiveListItemFlexColumnRenderer", "text", "runs"
        ]) as? [[String: Any]] ?? []

        if let artist = artist(fromRuns: runs) {
            return artist
        }
        return ""
    }

    private static func extractThumbnailURL(from renderer: [String: Any]) -> URL? {
        let thumbnails = dig(renderer, [
            "thumbnail", "musicThumbnailRenderer", "thumbnail", "thumbnails"
        ]) as? [[String: Any]] ?? []
        return bestThumbnailURL(from: thumbnails)
    }

    // MARK: - Utilidades compartidas (reutilizando JSONPath.swift)

    // Utilidades tomadas de JSONPath.swift (mismo módulo)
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

    // Lógica de artista tomada de SearchParser (mismo módulo)
    private static func artist(fromRuns runs: [[String: Any]]) -> String? {
        var fallback: String?
        for run in runs {
            guard let raw = run["text"] as? String else { continue }
            let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if text.isEmpty || isSeparator(text) { continue }
            if isAlbumLink(run) { continue }
            if runs.count > 1, isMetadataLabel(text) { continue }
            if looksLikeDuration(text) { continue }
            if looksLikeStats(text) { continue }

            if isArtistLink(run) {
                return text
            }
            if fallback == nil {
                fallback = text
            }
        }
        return fallback
    }

    private static func isSeparator(_ text: String) -> Bool {
        let stripped = text.replacingOccurrences(of: "•", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return stripped.isEmpty
    }

    private static func normalized(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "es"))
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func isMetadataLabel(_ text: String) -> Bool {
        let metadataLabels: Set<String> = [
            "cancion", "song", "video", "album", "artista", "artist",
            "lista de reproduccion", "playlist", "single", "sencillo",
            "episodio", "episode", "podcast", "perfil", "profile"
        ]
        return metadataLabels.contains(normalized(text))
    }

    private static func looksLikeDuration(_ text: String) -> Bool {
        text.range(of: #"^\d{1,2}:\d{2}(:\d{2})?$"#, options: .regularExpression) != nil
    }

    private static func looksLikeStats(_ text: String) -> Bool {
        let lower = normalized(text)
        if lower.range(of: #"^(19|20)\d{2}$"#, options: .regularExpression) != nil {
            return true
        }
        let markers = [
            "reproducciones", "reproduccion", "visualizaciones", "vistas",
            "usuarios mensuales", "canciones", "views", "plays", "monthly listeners"
        ]
        return markers.contains { lower.contains($0) }
    }

    private static func isAlbumLink(_ run: [String: Any]) -> Bool {
        if let pageType = dig(run, [
            "navigationEndpoint", "browseEndpoint",
            "browseEndpointContextSupportedConfigs",
            "browseEndpointContextMusicConfig", "pageType"
        ]) as? String, pageType.uppercased().contains("ALBUM") {
            return true
        }
        if let id = dig(run, ["navigationEndpoint", "browseEndpoint", "browseId"]) as? String, id.hasPrefix("MPREb_") {
            return true
        }
        return false
    }

    private static func isArtistLink(_ run: [String: Any]) -> Bool {
        if let pageType = dig(run, [
            "navigationEndpoint", "browseEndpoint",
            "browseEndpointContextSupportedConfigs",
            "browseEndpointContextMusicConfig", "pageType"
        ]) as? String, pageType.uppercased().contains("ARTIST") {
            return true
        }
        return false
    }

    // MARK: - Utilidades adicionales

    /// Igual a `SearchParser.firstWatchVideoId(in:)`, extrae videoId de watchEndpoint
    private static func firstWatchVideoId(in renderer: [String: Any]) -> String? {
        for case let watchEndpoint as [String: Any] in findAll(key: "watchEndpoint", in: renderer) {
            if let id = watchEndpoint["videoId"] as? String, !id.isEmpty {
                return id
            }
        }
        return nil
    }

    /// Igual a `SearchParser.bestThumbnailURL(from:)`, selecciona la miniatura de mayor resolución
    private static func bestThumbnailURL(from thumbnails: [[String: Any]]) -> URL? {
        let best = thumbnails.max { lhs, rhs in
            let lhsArea = intValue(lhs["width"]) * intValue(lhs["height"])
            let rhsArea = intValue(rhs["width"]) * intValue(rhs["height"])
            return lhsArea < rhsArea
        } ?? thumbnails.last

        guard let urlString = best?["url"] as? String else { return nil }
        return URL(string: urlString)
    }
}