import Foundation

enum SearchParser {
    static let metadataLabels: Set<String> = [
        "cancion", "song", "video", "album", "artista", "artist",
        "lista de reproduccion", "playlist", "single", "sencillo",
        "episodio", "episode", "podcast", "perfil", "profile"
    ]

    static func findAll(key: String, in value: Any) -> [Any] {
        var results: [Any] = []

        func walk(_ node: Any) {
            if let dictionary = node as? [String: Any] {
                if let match = dictionary[key] {
                    results.append(match)
                }
                for (_, child) in dictionary {
                    walk(child)
                }
            } else if let array = node as? [Any] {
                for child in array {
                    walk(child)
                }
            }
        }

        walk(value)
        return results
    }

    static func tracks(from json: [String: Any]) -> (tracks: [Track], skipped: Int) {
        let renderers = Self.findAll(key: "musicResponsiveListItemRenderer", in: json)
            .compactMap { $0 as? [String: Any] }

        var tracks: [Track] = []
        var skipped = 0
        for renderer in renderers {
            if let track = parseItem(renderer) {
                tracks.append(track)
            } else {
                skipped += 1
            }
        }
        return (tracks, skipped)
    }

    // MARK: - Resultados clasificados por tipo

    /// Valida la forma de una respuesta de búsqueda y clasifica sus filas por
    /// tipo (canción/álbum/playlist). Con `allowEmpty`, una lista vacía es
    /// válida (filtros activos); si no, lanza `noResults` como `searchResult`.
    static func itemsResult(
        from json: [String: Any],
        query: String,
        allowEmpty: Bool = false
    ) throws -> (items: [SearchItem], skipped: Int) {
        guard let contents = json["contents"] as? [String: Any] else {
            throw MusicphileError.unexpectedResponse.logged(
                originalCode: "missingContents",
                context: "searchParser"
            )
        }

        let recognizedContents = contents.isEmpty
            || contents["tabbedSearchResultsRenderer"] is [String: Any]
            || contents["sectionListRenderer"] is [String: Any]
        guard recognizedContents else {
            throw MusicphileError.unexpectedResponse.logged(
                originalCode: "unexpectedContentsShape",
                context: "searchParser"
            )
        }

        let result = items(from: json)
        if result.items.isEmpty && !allowEmpty {
            throw MusicphileError.noResults(query: query).logged(
                originalCode: "emptyResult",
                context: "searchParser"
            )
        }
        return result
    }

    /// Clasifica cada `musicResponsiveListItemRenderer` de la respuesta.
    ///
    /// Reglas verificadas contra `Fixtures/search.json` y búsquedas reales
    /// (26/12/2026, ver docs/innertube.md):
    /// - Álbum/playlists/artista llevan `navigationEndpoint.browseEndpoint`
    ///   a nivel de fila; los álbumes traen browseId «MPREb_...» y las
    ///   playlists «VL...».
    /// - Las canciones no tienen navegación a nivel de fila; su videoId está
    ///   en `playlistItemData` o en el overlay de reproducción.
    /// - Las filas de artista se clasifican con `kind == .artist`; las filas
    ///   de canal de usuario y pódcast (sin categoría en la interfaz) se
    ///   cuentan en `skipped`.
    static func items(from json: [String: Any]) -> (items: [SearchItem], skipped: Int) {
        let renderers = Self.findAll(key: "musicResponsiveListItemRenderer", in: json)
            .compactMap { $0 as? [String: Any] }

        var items: [SearchItem] = []
        var seenIDs: Set<String> = []
        var skipped = 0
        for renderer in renderers {
            guard let item = parseTypedItem(renderer) else {
                skipped += 1
                continue
            }
            // La misma canción puede venir en la tarjeta superior y en la
            // lista; se conserva la primera aparición.
            let dedupeKey = "\(item.kind.rawValue):\(item.id)"
            guard seenIDs.insert(dedupeKey).inserted else {
                continue
            }
            items.append(item)
        }
        return (items, skipped)
    }

    private static func parseTypedItem(_ renderer: [String: Any]) -> SearchItem? {
        // 1. Navegación a nivel de fila: álbumes, playlists y artistas.
        if let browse = dig(renderer, ["navigationEndpoint", "browseEndpoint"]) as? [String: Any] {
            let rawBrowseId = browse["browseId"] as? String
            let browseId = (rawBrowseId?.isEmpty == false) ? rawBrowseId : nil
            let pageType = ((dig(browse, [
                "browseEndpointContextSupportedConfigs",
                "browseEndpointContextMusicConfig", "pageType"
            ]) as? String)?.uppercased()) ?? ""

            if browseId?.hasPrefix("MPREb_") == true || pageType.contains("ALBUM") {
                // Sin browseId (respuestas sanitizadas) el item se muestra
                // como texto; el id de lista usa el título como respaldo.
                let id = browseId ?? "album-\(extractTitle(from: renderer))"
                return typedItem(id: id, kind: .album, browseId: browseId, renderer: renderer)
            }
            if browseId?.hasPrefix("VL") == true || pageType.contains("PLAYLIST") {
                // En el fixture sanitizado el browseEndpoint no trae browseId;
                // el playlistId sigue disponible en el overlay (ruta verificada).
                let playlistId = browseId ?? extractPlaylistId(from: renderer)
                let id = playlistId ?? "playlist-\(extractTitle(from: renderer))"
                return typedItem(id: id, kind: .playlist, browseId: playlistId, renderer: renderer)
            }
            if pageType.contains("ARTIST") {
                let id = browseId ?? "artist-\(extractTitle(from: renderer))"
                return typedItem(id: id, kind: .artist, browseId: browseId, renderer: renderer)
            }
            // Canales de usuario, pódcasts y otros tipos sin categoría.
            return nil
        }

        // 2. Canción: videoId en playlistItemData o en el overlay.
        if let videoId = extractVideoId(from: renderer), !videoId.isEmpty {
            return SearchItem(
                id: videoId,
                kind: .song,
                title: extractTitle(from: renderer),
                artist: extractArtist(from: renderer),
                thumbnailURL: extractThumbnailURL(from: renderer)
            )
        }
        return nil
    }

    /// `playlistId` del overlay de reproducción. Verificado en
    /// `Fixtures/search.json` para las 6 filas de playlist (la sanitización
    /// eliminó el `browseId` de `navigationEndpoint.browseEndpoint`).
    private static func extractPlaylistId(from renderer: [String: Any]) -> String? {
        let raw = dig(renderer, [
            "overlay", "musicItemThumbnailOverlayRenderer", "content",
            "musicPlayButtonRenderer", "playNavigationEndpoint",
            "watchPlaylistEndpoint", "playlistId"
        ]) as? String
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func typedItem(
        id: String,
        kind: SearchItemKind,
        browseId: String?,
        renderer: [String: Any]
    ) -> SearchItem {
        SearchItem(
            id: id,
            kind: kind,
            title: extractTitle(from: renderer),
            artist: extractArtist(from: renderer),
            thumbnailURL: extractThumbnailURL(from: renderer),
            browseId: browseId
        )
    }

    /// Valida la estructura de una respuesta de búsqueda antes de decidir si
    /// está vacía. Un JSON válido sin pistas produce `noResults`; una respuesta
    /// con forma inesperada produce `unexpectedResponse`.
    static func searchResult(
        from json: [String: Any],
        query: String
    ) throws -> (tracks: [Track], skipped: Int) {
        guard let contents = json["contents"] as? [String: Any] else {
            throw MusicphileError.unexpectedResponse.logged(
                originalCode: "missingContents",
                context: "searchParser"
            )
        }

        let recognizedContents = contents.isEmpty
            || contents["tabbedSearchResultsRenderer"] is [String: Any]
            || contents["sectionListRenderer"] is [String: Any]
        guard recognizedContents else {
            throw MusicphileError.unexpectedResponse.logged(
                originalCode: "unexpectedContentsShape",
                context: "searchParser"
            )
        }

        let result = tracks(from: json)
        guard !result.tracks.isEmpty else {
            throw MusicphileError.noResults(query: query).logged(
                originalCode: "emptyResult",
                context: "searchParser"
            )
        }
        return result
    }

    static func radioTracks(from json: [String: Any]) -> [Track] {
        let renderers = Self.findAll(key: "playlistPanelVideoRenderer", in: json)
            .compactMap { $0 as? [String: Any] }

        return renderers.compactMap(parseRadioItem)
    }

    private static func parseRadioItem(_ renderer: [String: Any]) -> Track? {
        guard let videoId = renderer["videoId"] as? String, !videoId.isEmpty else {
            return nil
        }

        let titleRuns = dig(renderer, ["title", "runs"]) as? [[String: Any]] ?? []
        let title = titleRuns
            .compactMap { $0["text"] as? String }
            .joined()
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let longBylineRuns = dig(renderer, ["longBylineText", "runs"]) as? [[String: Any]] ?? []
        let shortBylineRuns = dig(renderer, ["shortBylineText", "runs"]) as? [[String: Any]] ?? []
        let artist = artist(fromRuns: longBylineRuns)
            ?? artist(fromRuns: shortBylineRuns)
            ?? ""

        let thumbnails = dig(renderer, ["thumbnail", "thumbnails"]) as? [[String: Any]] ?? []
        let thumbnailURL = bestThumbnailURL(from: thumbnails)

        return Track(
            id: videoId,
            title: title.isEmpty ? "Sin título" : title,
            artist: artist,
            thumbnailURL: thumbnailURL
        )
    }

    static func parseItem(_ renderer: [String: Any]) -> Track? {
        guard let videoId = extractVideoId(from: renderer), !videoId.isEmpty else {
            return nil
        }

        let title = extractTitle(from: renderer)
        let artist = extractArtist(from: renderer)
        let thumbnailURL = extractThumbnailURL(from: renderer)

        return Track(id: videoId, title: title, artist: artist, thumbnailURL: thumbnailURL)
    }

    static func extractVideoId(from renderer: [String: Any]) -> String? {
        if let id = dig(renderer, ["playlistItemData", "videoId"]) as? String, !id.isEmpty {
            return id
        }

        if let overlay = renderer["overlay"],
           let id = firstWatchVideoId(in: overlay) {
            return id
        }

        if let thumbnailRenderer = dig(renderer, [
            "overlay", "musicItemThumbnailOverlayRenderer"
        ]), let id = firstWatchVideoId(in: thumbnailRenderer) {
            return id
        }

        return firstWatchVideoId(in: renderer)
    }

    private static func firstWatchVideoId(in value: Any) -> String? {
        for case let watchEndpoint as [String: Any] in Self.findAll(key: "watchEndpoint", in: value) {
            if let id = watchEndpoint["videoId"] as? String, !id.isEmpty {
                return id
            }
        }
        return nil
    }

    static func extractTitle(from renderer: [String: Any]) -> String {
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

    static func extractArtist(from renderer: [String: Any]) -> String {
        let runs = dig(renderer, [
            "flexColumns", 1, "musicResponsiveListItemFlexColumnRenderer", "text", "runs"
        ]) as? [[String: Any]] ?? []

        if let artist = artist(fromRuns: runs) {
            return artist
        }

        // Los resultados destacados de la tarjeta superior no repiten el artista en
        // flexColumns[1], pero sí en la etiqueta de accesibilidad del botón de play:
        // "Reproducir <título> - <artista>".
        if let label = dig(renderer, [
            "overlay", "musicItemThumbnailOverlayRenderer", "content",
            "musicPlayButtonRenderer", "accessibilityPlayData", "accessibilityData", "label"
        ]) as? String,
           let range = label.range(of: " - ") {
            let artist = label[range.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines)
            if !artist.isEmpty { return artist }
        }

        return ""
    }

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
        metadataLabels.contains(normalized(text))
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

    private static func endpointPageType(_ run: [String: Any]) -> String? {
        dig(run, [
            "navigationEndpoint", "browseEndpoint",
            "browseEndpointContextSupportedConfigs",
            "browseEndpointContextMusicConfig", "pageType"
        ]) as? String
    }

    private static func browseId(_ run: [String: Any]) -> String? {
        dig(run, ["navigationEndpoint", "browseEndpoint", "browseId"]) as? String
    }

    private static func isAlbumLink(_ run: [String: Any]) -> Bool {
        if let pageType = endpointPageType(run), pageType.uppercased().contains("ALBUM") {
            return true
        }
        if let id = browseId(run), id.hasPrefix("MPREb_") {
            return true
        }
        return false
    }

    private static func isArtistLink(_ run: [String: Any]) -> Bool {
        if let pageType = endpointPageType(run), pageType.uppercased().contains("ARTIST") {
            return true
        }
        return false
    }

    static func extractThumbnailURL(from renderer: [String: Any]) -> URL? {
        let thumbnails = dig(renderer, [
            "thumbnail", "musicThumbnailRenderer", "thumbnail", "thumbnails"
        ]) as? [[String: Any]] ?? []
        return bestThumbnailURL(from: thumbnails)
    }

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
