import Foundation

/// Parser para respuestas de `/browse` de playlists (perfil `WEB_REMIX`).
/// Extrae la información de la playlist, su cabecera y las pistas.
public enum PlaylistParser {
    /// Intenta parsear un diccionario JSON de respuesta de playlist.
    /// - Parameter json: El objeto JSON completo de la respuesta `/browse`.
    /// - Returns: Un `PlaylistSummary` con los datos extraídos, o `nil` si la estructura no es la esperada.
    public static func parse(from json: [String: Any]) -> PlaylistSummary? {
        // 1. Navegar hasta el musicPlaylistShelfRenderer
        guard let contents = json["contents"] as? [String: Any],
            let browseResults = contents["twoColumnBrowseResultsRenderer"] as? [String: Any],
            let secondaryContents = browseResults["secondaryContents"] as? [String: Any],
            let sectionList = secondaryContents["sectionListRenderer"] as? [String: Any],
            let contentsArray = sectionList["contents"] as? [[String: Any]],
            !contentsArray.isEmpty else { return nil }

        // El primer contenido es el musicPlaylistShelfRenderer, navegando desde contents
        // Ruta: contents.twoColumnBrowseResultsRenderer.secondaryContents.sectionListRenderer.contents[0].musicPlaylistShelfRenderer
        guard let musicShelfRenderer = dig(contents, [
            "twoColumnBrowseResultsRenderer", "secondaryContents",
            "sectionListRenderer", "contents", 0, "musicPlaylistShelfRenderer"
        ]) as? [String: Any] else { return nil }
        let playlistShelf = musicShelfRenderer
        guard let musicPlaylist = playlistShelf["musicPlaylistShelfRenderer"] as? [String: Any] else { return nil }

        // 2. Extraer datos de la cabecera de la playlist
        let title = extractPlaylistTitle(from: musicPlaylist)
        let trackCount = extractPlaylistTrackCount(from: musicPlaylist)
        let duration = extractPlaylistDuration(from: musicPlaylist)
        let thumbnailURL = extractPlaylistThumbnail(from: musicPlaylist)
        let description = extractPlaylistDescription(from: musicPlaylist)
        let browseId = extractPlaylistBrowseId(from: musicPlaylist)

        // 3. Extraer pistas (musicResponsiveListItemRenderer dentro de musicPlaylistShelfRenderer.contents)
        var tracks: [Track] = []
        if let shelfContents = musicPlaylist["contents"] as? [[String: Any]] {
            for renderer in shelfContents {
                if let track = parseTrack(from: renderer) {
                    tracks.append(track)
                }
            }
        }

        return PlaylistSummary(
            id: browseId ?? "",
            title: title,
            owner: extractPlaylistOwner(from: musicPlaylist),
            trackCount: trackCount,
            duration: duration,
            thumbnailURL: thumbnailURL,
            browseId: browseId
        )
    }

    // MARK: - Rutas auxiliares

    private static func extractPlaylistTitle(from shelf: [String: Any]) -> String {
        // Ruta: musicResponsiveHeaderRenderer.title.runs[0].text
        let header = dig(shelf, ["musicResponsiveHeaderRenderer", "title", "runs"]) as? [[String: Any]] ?? []
        return header.first?["text"] as? String ?? "Sin título"
    }

    private static func extractPlaylistTrackCount(from shelf: [String: Any]) -> Int? {
        // Ruta: musicResponsiveHeaderRenderer.secondSubtitle.runs[].text - ej. "25 canciones"
        let runs = dig(shelf, ["musicResponsiveHeaderRenderer", "secondSubtitle", "runs"]) as? [[String: Any]] ?? []
        guard let text = runs.first?["text"] as? String else { return nil }
        return intValue(text)
    }

    private static func extractPlaylistDuration(from shelf: [String: Any]) -> TimeInterval? {
        // La duración total de la playlist viene del secondSubtitle, ej. "1 hora y 49 minutos"
        let runs = dig(shelf, ["musicResponsiveHeaderRenderer", "secondSubtitle", "runs"]) as? [[String: Any]] ?? []
        guard let text = runs.first?["text"] as? String else { return nil }

        // Patrón simple: dividir por " y " para separar horas y minutos
        var hours: Int = 0, minutes: Int = 0
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = trimmed.components(separatedBy: " y ")

        if parts.count == 2 {
            // Patrón "X horas y Y minutos"
            if let hoursString = parts[0].components(separatedBy: " ").first,
                let hoursVal = Int(hoursString.trimmingCharacters(in: .whitespaces)),
                let minutesString = parts[1].components(separatedBy: " ").first,
                    let minutesVal = Int(minutesString.trimmingCharacters(in: .whitespaces)) {
                hours = hoursVal
                minutes = minutesVal
            }
        } else if parts.count == 1 {
            // Patrón "X minutos" (o horas sin el "y")
            if let minutesVal = Int(parts[0].components(separatedBy: " ").first ?? "0".trimmingCharacters(in: .whitespaces)) {
                minutes = minutesVal
            }
        }
        let totalSeconds = TimeInterval(hours * 3600 + minutes * 60)
        return totalSeconds > 0 ? totalSeconds : nil
    }

    private static func extractPlaylistThumbnail(from shelf: [String: Any]) -> URL? {
        // Ruta: musicResponsiveHeaderRenderer.thumbnail.musicThumbnailRenderer.thumbnail.thumbnails[] mayor
        let thumbnails = dig(shelf, [
            "musicResponsiveHeaderRenderer", "thumbnail", "musicThumbnailRenderer", "thumbnail", "thumbnails"
        ]) as? [[String: Any]] ?? []
        guard !thumbnails.isEmpty else { return nil }
        let best = thumbnails.max { lhs, rhs in
            let lhsArea = intValue(lhs["width"]) * intValue(lhs["height"])
            let rhsArea = intValue(rhs["width"]) * intValue(rhs["height"])
            return lhsArea < rhsArea
        }
        guard let urlString = best?["url"] as? String else { return nil }
        return URL(string: urlString)
    }

    private static func extractPlaylistDescription(from shelf: [String: Any]) -> String? {
        // Ruta: musicResponsiveHeaderRenderer.description.musicDescriptionShelfRenderer.description.runs[].text
        let desc = dig(shelf, [
            "musicResponsiveHeaderRenderer", "description", "musicDescriptionShelfRenderer", "description", "runs"
        ]) as? [[String: Any]] ?? []
        return desc.first?["text"] as? String
    }

    private static func extractPlaylistOwner(from shelf: [String: Any]) -> String? {
        // Ruta: musicResponsiveHeaderRenderer.facepile.avatarStackViewModel.text.content
        let owner = dig(shelf, [
            "musicResponsiveHeaderRenderer", "facepile", "avatarStackViewModel", "text", "content"
        ]) as? String
        return owner?.isEmpty == false ? owner : nil
    }

    private static func extractPlaylistBrowseId(from shelf: [String: Any]) -> String? {
        // Desde el shelf actual:
        if let id = dig(shelf, ["playlistId"]) as? String, !id.isEmpty {
            return id
        }
        // Desde la ruta completa
        return dig(shelf, [
            "contents", "twoColumnBrowseResultsRenderer", "secondaryContents",
            "sectionListRenderer", "contents", 0, "musicPlaylistShelfRenderer", "playlistId"
        ]) as? String
    }

    // MARK: - Parseo de pistas

    private static func parseTrack(from renderer: [String: Any]) -> Track? {
        guard let videoId = extractVideoId(from: renderer), !videoId.isEmpty else { return nil }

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
        // 3. navigationEndpoint.watchEndpoint.videoId
        if let id = dig(renderer, ["navigationEndpoint", "watchEndpoint", "videoId"]) as? String, !id.isEmpty {
            return id
        }
        return nil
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
        let runs = dig(renderer, [
            "flexColumns", 1, "musicResponsiveListItemFlexColumnRenderer", "text", "runs"
        ]) as? [[String: Any]] ?? []

        if let a = artist(fromRuns: runs) {
            return a
        }
        return ""
    }

    private static func extractThumbnailURL(from renderer: [String: Any]) -> URL? {
        let thumbnails = dig(renderer, [
            "thumbnail", "musicThumbnailRenderer", "thumbnail", "thumbnails"
        ]) as? [[String: Any]] ?? []
        return bestThumbnailURL(from: thumbnails)
    }

    // Helper: artist from runs (reutilizable)
    private static func artist(fromRuns runs: [[String: Any]]) -> String? {
        var fallback: String?
        for run in runs {
            guard let raw = run["text"] as? String else { continue }
            let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if text.isEmpty || isSeparator(text) { continue }
            if isMetadataLabel(text) { continue }
            if looksLikeDuration(text) { continue }
            if looksLikeStats(text) { continue }

            // En playlists, el primer texto que no sea separador/metadata suele ser el artista
            if fallback == nil {
                fallback = text
            }
        }
        return fallback
    }

    // Utilidades compartidas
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

    // MARK: - Utilidades de miniatura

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
}