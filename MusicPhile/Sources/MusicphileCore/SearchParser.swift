import Foundation

/// Parser de la respuesta `/search` (perfil WEB_REMIX).
/// Clasifica cada fila en canción, álbum, playlist o artista, y extrae los datos
/// comunes (título, artista, miniatura) de forma compartida con los demás parsers.
enum SearchParser {

    /// Etiquetas de metadato que no son nombres de artista.
    static let metadataLabels: Set<String> = [
        "cancion", "song", "video", "album", "artista", "artist",
        "lista de reproduccion", "playlist", "single", "sencillo",
        "episodio", "episode", "podcast", "perfil", "profile"
    ]

    // MARK: - Búsqueda recursiva

    /// Recorre todo el árbol JSON y devuelve los valores de una clave dada.
    /// Se usa para encontrar las filas sin depender de una ruta fija.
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

    // MARK: - Canciones sin clasificar (usado por búsquedas antiguas)

    /// Extrae todas las canciones de la respuesta y cuenta las filas que no tienen videoId.
    static func tracks(from json: [String: Any]) -> (tracks: [Track], skipped: Int) {
        let renderers = findAll(key: "musicResponsiveListItemRenderer", in: json)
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

    /// Valida la forma de la respuesta y clasifica sus filas.
    /// - Parameter allowEmpty: con un filtro activo, una lista vacía es válida;
    ///   sin filtro, una lista vacía lanza `noResults`.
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

        // `contents` debe tener la forma de búsqueda conocida. Si no, la estructura cambió.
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
    /// Quita duplicados por tipo e identificador (la misma canción puede venir en
    /// la tarjeta superior y en la lista).
    static func items(from json: [String: Any]) -> (items: [SearchItem], skipped: Int) {
        let renderers = findAll(key: "musicResponsiveListItemRenderer", in: json)
            .compactMap { $0 as? [String: Any] }

        var items: [SearchItem] = []
        var seenIDs: Set<String> = []
        var skipped = 0
        for renderer in renderers {
            guard let item = parseTypedItem(renderer) else {
                skipped += 1
                continue
            }
            let dedupeKey = "\(item.kind.rawValue):\(item.id)"
            guard seenIDs.insert(dedupeKey).inserted else { continue }
            items.append(item)
        }
        return (items, skipped)
    }

    /// Clasifica una fila de búsqueda.
    ///
    /// Orden de reglas:
    /// 1. Filas con `navigationEndpoint.browseEndpoint`: álbum, playlist o artista.
    /// 2. Filas sin navegación pero con videoId: canción.
    /// 3. Lo demás: `nil`, se cuenta como omitido.
    private static func parseTypedItem(_ renderer: [String: Any]) -> SearchItem? {
        // 1. Navegación a nivel de fila.
        if let browse = dig(renderer, ["navigationEndpoint", "browseEndpoint"]) as? [String: Any] {
            // Un browseId vacío se trata como ausente.
            let browseId = (browse["browseId"] as? String).flatMap { $0.isEmpty ? nil : $0 }
            let pageType = ((dig(browse, [
                "browseEndpointContextSupportedConfigs",
                "browseEndpointContextMusicConfig", "pageType"
            ]) as? String) ?? "").uppercased()

            // Álbum: browseId MPREb_... o pageType de álbum.
            // Sin browseId, el id de respaldo usa el título; la interfaz lo muestra sin navegación.
            if browseId?.hasPrefix("MPREb_") == true || pageType.contains("ALBUM") {
                let id = browseId ?? "album-\(extractTitle(from: renderer))"
                return typedItem(id: id, kind: .album, browseId: browseId, renderer: renderer)
            }

            // Playlist: browseId VL... o pageType de playlist.
            // Si el browseId no está, se usa el playlistId del overlay de reproducción.
            if browseId?.hasPrefix("VL") == true || pageType.contains("PLAYLIST") {
                let playlistId = browseId ?? extractPlaylistId(from: renderer)
                let id = playlistId ?? "playlist-\(extractTitle(from: renderer))"
                return typedItem(id: id, kind: .playlist, browseId: playlistId, renderer: renderer)
            }

            // Artista. Dos casos:
            // - pageType de artista: caso normal.
            // - Sin pageType y con browseId UC...: algunas respuestas no traen pageType.
            // En fixtures sanitizados el browseId puede faltar, pero el pageType
            // conserva que la fila es un artista; se muestra sin navegación.
            let looksLikeArtist = pageType.contains("ARTIST")
                || (pageType.isEmpty && browseId?.hasPrefix("UC") == true)
            if looksLikeArtist {
                let title = extractTitle(from: renderer)
                let id = browseId ?? "artist-\(title)"
                return typedItem(id: id, kind: .artist, browseId: browseId, renderer: renderer)
            }

            // Canales de usuario, pódcasts y otros tipos sin categoría en la interfaz.
            return nil
        }

        // 2. Canción: se identifica por videoId, sin navegación a nivel de fila.
        if let videoId = extractVideoId(from: renderer), !videoId.isEmpty {
            return SearchItem(
                id: videoId,
                kind: .song,
                title: extractTitle(from: renderer),
                artist: extractArtist(from: renderer),
                thumbnailURL: extractThumbnailURL(from: renderer)
            )
        }

        // 3. Sin categoría reconocible.
        return nil
    }

    /// playlistId del overlay de reproducción. Verificado en `Fixtures/search.json`
    /// para las filas de playlist, cuando la sanitización eliminó el browseId.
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

    /// Construye un `SearchItem` de álbum, playlist o artista con los datos comunes.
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

    // MARK: - Validación y radio

    /// Valida la estructura antes de decidir si una búsqueda está vacía.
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

    /// Pistas de la radio (`/next`), leídas de `playlistPanelVideoRenderer`.
    static func radioTracks(from json: [String: Any]) -> [Track] {
        let renderers = findAll(key: "playlistPanelVideoRenderer", in: json)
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

        return Track(
            id: videoId,
            title: title.isEmpty ? "Sin título" : title,
            artist: artist,
            thumbnailURL: bestThumbnailURL(from: thumbnails)
        )
    }

    // MARK: - Extracción común (canciones)

    /// Convierte una fila de canción en `Track`. Devuelve `nil` si no hay videoId.
    static func parseItem(_ renderer: [String: Any]) -> Track? {
        guard let videoId = extractVideoId(from: renderer), !videoId.isEmpty else {
            return nil
        }
        return Track(
            id: videoId,
            title: extractTitle(from: renderer),
            artist: extractArtist(from: renderer),
            thumbnailURL: extractThumbnailURL(from: renderer)
        )
    }

    /// videoId de una fila, probando en orden: playlistItemData, overlay y cualquier watchEndpoint.
    static func extractVideoId(from renderer: [String: Any]) -> String? {
        if let id = dig(renderer, ["playlistItemData", "videoId"]) as? String, !id.isEmpty {
            return id
        }
        if let overlay = renderer["overlay"], let id = firstWatchVideoId(in: overlay) {
            return id
        }
        if let thumbnailRenderer = dig(renderer, ["overlay", "musicItemThumbnailOverlayRenderer"]),
           let id = firstWatchVideoId(in: thumbnailRenderer) {
            return id
        }
        return firstWatchVideoId(in: renderer)
    }

    /// Primer videoId de un watchEndpoint dentro del valor dado.
    private static func firstWatchVideoId(in value: Any) -> String? {
        for case let watchEndpoint as [String: Any] in findAll(key: "watchEndpoint", in: value) {
            if let id = watchEndpoint["videoId"] as? String, !id.isEmpty {
                return id
            }
        }
        return nil
    }

    /// Título: primer texto no vacío de la primera columna. Si no hay, «Sin título».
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

    /// Artista: primero de la segunda columna; si no está, de la etiqueta de accesibilidad
    /// del botón de reproducción («Reproducir <título> - <artista>»).
    static func extractArtist(from renderer: [String: Any]) -> String {
        let runs = dig(renderer, [
            "flexColumns", 1, "musicResponsiveListItemFlexColumnRenderer", "text", "runs"
        ]) as? [[String: Any]] ?? []

        if let artist = artist(fromRuns: runs) {
            return artist
        }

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

    /// Elige el nombre de artista entre los runs de una columna.
    /// Prefiere el run enlazado a una página de artista; si no hay, el primero válido.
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

    // MARK: - Filtros de texto

    /// Separadores como «•» o espacios.
    private static func isSeparator(_ text: String) -> Bool {
        text.replacingOccurrences(of: "•", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .isEmpty
    }

    /// Texto normalizado para comparar: sin mayúsculas ni acentos.
    private static func normalized(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "es"))
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func isMetadataLabel(_ text: String) -> Bool {
        metadataLabels.contains(normalized(text))
    }

    /// Duraciones tipo «3:45» o «1:02:03».
    private static func looksLikeDuration(_ text: String) -> Bool {
        text.range(of: #"^\d{1,2}:\d{2}(:\d{2})?$"#, options: .regularExpression) != nil
    }

    /// Años y textos de estadísticas («1.2M reproducciones», «2 millones de vistas»).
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

    // MARK: - Enlaces de un run

    /// `pageType` del endpoint de un run, si existe.
    private static func endpointPageType(_ run: [String: Any]) -> String? {
        dig(run, [
            "navigationEndpoint", "browseEndpoint",
            "browseEndpointContextSupportedConfigs",
            "browseEndpointContextMusicConfig", "pageType"
        ]) as? String
    }

    /// browseId de un run, si existe.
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

    // MARK: - Miniatura

    /// Miniatura de mayor área (ancho × alto) de una fila.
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
