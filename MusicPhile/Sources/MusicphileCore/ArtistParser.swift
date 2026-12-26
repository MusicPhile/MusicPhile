import Foundation

/// Parser para respuestas de `/browse` de artistas (perfil `WEB_REMIX`).
/// Extrae la información del artista, sus canciones más escuchadas y los carruseles.
public enum ArtistParser {
    /// Intenta parsear un diccionario JSON de respuesta de artista.
    /// - Parameter json: El objeto JSON completo de la respuesta `/browse`.
    /// - Returns: Un `Artist` con los datos extraídos, o `nil` si la estructura no es la esperada.
    public static func parse(from json: [String: Any]) -> Artist? {
        // 1. Navegar hasta singleColumnBrowseResultsRenderer
        guard let contents = json["contents"] as? [String: Any],
            let browseResults = contents["singleColumnBrowseResultsRenderer"] as? [String: Any],
            let tabRenderer = browseResults["tabs"] as? [[String: Any]],
            let firstTab = tabRenderer.first,
            let content = firstTab["content"] as? [String: Any],
            let sectionList = content["sectionListRenderer"] as? [String: Any],
            let contentsArray = sectionList["contents"] as? [[String: Any]],
            !contentsArray.isEmpty else { return nil }

        // El primer contenido es el musicShelfRenderer de "Canciones más escuchadas"
        let firstContent = contentsArray[0]
        guard let musicShelf = firstContent["musicShelfRenderer"] as? [String: Any] else { return nil }

        // 2. Extraer datos del artista de la cabecera
        let name = extractArtistName(from: musicShelf)
        let description = extractArtistDescription(from: musicShelf)
        let thumbnailURL = extractArtistThumbnail(from: musicShelf)
        let monthlyListeners = extractMonthlyListeners(from: musicShelf)
        let browseId = extractArtistBrowseId(from: musicShelf)

        // 3. Extraer pistas de "Canciones más escuchadas"
        var popularTracks: [Track] = []
        if let shelfContents = musicShelf["contents"] as? [[String: Any]] {
            for renderer in shelfContents {
                if let track = parseTrack(from: renderer) {
                    popularTracks.append(track)
                }
            }
        }

        return Artist(
            id: browseId ?? "",
            name: name,
            description: description,
            monthlyListeners: monthlyListeners,
            thumbnailURL: thumbnailURL,
            browseId: browseId
        )
    }

    // MARK: - Rutas auxiliares

    private static func extractArtistName(from shelf: [String: Any]) -> String {
        let runs = dig(shelf, ["title", "runs"]) as? [[String: Any]] ?? []
        return runs.first?["text"] as? String ?? ""
    }

    private static func extractArtistDescription(from shelf: [String: Any]) -> String? {
        let desc = dig(shelf, [
            "description", "musicDescriptionShelfRenderer", "description", "runs"
        ]) as? [[String: Any]] ?? []
        return desc.first?["text"] as? String
    }

    private static func extractArtistThumbnail(from shelf: [String: Any]) -> URL? {
        let thumbnails = dig(shelf, [
            "thumbnail", "musicThumbnailRenderer", "thumbnail", "thumbnails"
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

    private static func extractMonthlyListeners(from shelf: [String: Any]) -> String? {
        let runs = dig(shelf, ["monthlyListenerCount", "runs"]) as? [[String: Any]] ?? []
        if let text = runs.first?["text"] as? String, !text.isEmpty {
            return text
        }
        let headerRuns = dig(shelf, [
            "musicImmersiveHeaderRenderer", "monthlyListenerCount", "runs"
        ]) as? [[String: Any]] ?? []
        return headerRuns.first?["text"] as? String
    }

    private static func extractArtistBrowseId(from shelf: [String: Any]) -> String? {
        let browseId = dig(shelf, [
            "straplineTextOne", "runs", 0, "navigationEndpoint", "browseEndpoint", "browseId"
        ]) as? String
        if let id = browseId, !id.isEmpty {
            return id
        }
        return dig(shelf, [
            "musicImmersiveHeaderRenderer", "title", "runs", 0,
            "navigationEndpoint", "browseEndpoint", "browseId"
        ]) as? String
    }

    // MARK: - Pistas y extractores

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

    // Parsing de un carrusel (musicCarouselShelfRenderer)
    private static func parseArtistCarousel(from content: [String: Any]) -> [CarouselItem] {
        guard let carousel = content["musicCarouselShelfRenderer"] as? [String: Any] else { return [] }

        let itemsContent = dig(content, ["contents"]) as? [[String: Any]] ?? []
        var items: [CarouselItem] = []

        for renderer in itemsContent {
            if let twoRow = renderer["musicTwoRowItemRenderer"] as? [String: Any] {
                let itemTitle = extractTwoRowTitle(from: twoRow)
                let itemSubtitle = extractTwoRowSubtitle(from: twoRow)
                let itemThumb = extractTwoRowThumbnail(from: twoRow)
                let itemBrowseId = extractTwoRowBrowseId(from: twoRow)
                let itemVideoId = extractTwoRowVideoId(from: twoRow)

                let type: ItemType = itemBrowseId?.uppercased().contains("RDCL") == true ? .playlist : .track

                items.append(CarouselItem(
                    id: itemVideoId ?? itemBrowseId ?? "",
                    title: itemTitle,
                    subtitle: itemSubtitle,
                    thumbnailURL: itemThumb,
                    type: type,
                    browseId: itemBrowseId
                ))
            }
        }

        return items
    }

    private static func extractTwoRowTitle(from twoRow: [String: Any]) -> String {
        let title = dig(twoRow, ["title", "runs"]) as? [[String: Any]] ?? []
        return title.first?["text"] as? String ?? "Sin título"
    }

    private static func extractTwoRowSubtitle(from twoRow: [String: Any]) -> String? {
        let subtitle = dig(twoRow, ["subtitle", "runs"]) as? [[String: Any]] ?? []
        guard let text = subtitle.first?["text"] as? String, !text.isEmpty else { return nil }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func extractTwoRowThumbnail(from twoRow: [String: Any]) -> URL? {
        let thumb = dig(twoRow, [
            "thumbnailRenderer", "musicThumbnailRenderer", "thumbnail", "thumbnails"
        ]) as? [[String: Any]] ?? []
        guard !thumb.isEmpty else { return nil }
        let best = thumb.max { lhs, rhs in
            let lhsArea = intValue(lhs["width"]) * intValue(lhs["height"])
            let rhsArea = intValue(rhs["width"]) * intValue(rhs["height"])
            return lhsArea < rhsArea
        }
        guard let urlString = best?["url"] as? String else { return nil }
        return URL(string: urlString)
    }

    private static func extractTwoRowBrowseId(from twoRow: [String: Any]) -> String? {
        dig(twoRow, ["navigationEndpoint", "browseEndpoint", "browseId"]) as? String
    }

    private static func extractTwoRowVideoId(from twoRow: [String: Any]) -> String? {
        if let videoId = dig(twoRow, ["playlistItemData", "videoId"]) as? String, !videoId.isEmpty {
            return videoId
        }
        if let overlayId = dig(twoRow, [
            "overlay", "musicItemThumbnailOverlayRenderer", "content",
            "musicPlayButtonRenderer", "playNavigationEndpoint", "watchEndpoint", "videoId"
        ]) as? String, !overlayId.isEmpty {
            return overlayId
        }
        if let watchId = dig(twoRow, ["navigationEndpoint", "watchEndpoint", "videoId"]) as? String, !watchId.isEmpty {
            return watchId
        }
        return nil
    }

    // MARK: - extractVideoId

    /// Extrae videoId probando múltiples rutas desde un renderer de pista.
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

    // MARK: - Utilidades compartidas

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

    // Lógica de artista a partir de runs
    private static func artist(fromRuns runs: [[String: Any]]) -> String? {
        var fallback: String?
        for run in runs {
            guard let raw = run["text"] as? String else { continue }
            let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if text.isEmpty || isSeparator(text) { continue }
            if isMetadataLabel(text) { continue }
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

    private static func isMetadataLabel(_ text: String) -> Bool {
        let lower = normalized(text)
        let metadataLabels: Set<String> = [
            "cancion", "song", "video", "album", "artista", "artist",
            "lista de reproduccion", "playlist", "single", "sencillo",
            "episodio", "episode", "podcast", "perfil", "profile"
        ]
        return metadataLabels.contains(lower)
    }

    private static func normalized(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "es"))
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func isSeparator(_ text: String) -> Bool {
        let stripped = text.replacingOccurrences(of: "•", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return stripped.isEmpty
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