import Foundation

/// Parser para respuestas de `/browse` de inicio (perfil `WEB_REMIX`).
/// Extrae las secciones de la pantalla principal: carruseles y shelves.
public enum HomeParser {
    /// Intenta parsear un diccionario JSON de respuesta de inicio.
    /// - Parameter json: El objeto JSON completo de la respuesta `/browse`.
    /// - Returns: Una sección `HomeSection` con los datos extraídos, o `nil` si la estructura no es la esperada.
    public static func parse(from json: [String: Any]) -> HomeSection? {
        // 1. Navegar hasta singleColumnBrowseResultsRenderer
        guard let contents = json["contents"] as? [String: Any],
            let browseResults = contents["singleColumnBrowseResultsRenderer"] as? [String: Any],
            let tabRenderer = browseResults["tabs"] as? [[String: Any]],
            let firstTab = tabRenderer.first,
            let content = firstTab["content"] as? [String: Any],
            let sectionList = content["sectionListRenderer"] as? [String: Any],
            let contentsArray = sectionList["contents"] as? [[String: Any]],
            !contentsArray.isEmpty else { return nil }

        // La estructura de contents[] según innertube.md:
        // [0] = musicCarouselShelfRenderer "Mixes de canciones" (20 items musicResponsiveListItemRenderer)
        // [1] = musicCarouselShelfRenderer "Temas relajantes" (10 items musicTwoRowItemRenderer)
        // [2] = musicTastebuilderShelfRenderer (ignorar para catálogo)

        // Parsear el carrusel [0]: "Mixes de canciones"
        let mixesCarousel: [CarouselItem]
        if contentsArray.indices.contains(0),
            let carousel0 = contentsArray[0]["musicCarouselShelfRenderer"] as? [String: Any] {
            mixesCarousel = parseHomeCarousel(from: carousel0, sectionTitle: "Mixes de canciones")
        } else {
            mixesCarousel = []
        }

        // Parsear el carrusel [1]: "Temas relajantes"
        let relaxingCarousel: [CarouselItem]
        if contentsArray.indices.contains(1),
            let carousel1 = contentsArray[1]["musicCarouselShelfRenderer"] as? [String: Any] {
            relaxingCarousel = parseHomeCarousel(from: carousel1, sectionTitle: "Temas relajantes")
        } else {
            relaxingCarousel = []
        }

        // Combinar items de ambos carruseles para esta sección
        let allItems = mixesCarousel + relaxingCarousel

        // Determinar título de la sección (usar el título del primer carrusel o "Inicio")
        let sectionTitle = allItems.isEmpty ? "Inicio" : "Mixes de canciones"

        return HomeSection(
            id: HomeSectionID.mixesDeCanciones,
            title: sectionTitle,
            items: allItems
        )
    }

    // MARK: - Rutas auxiliares

    /// Parsea un `musicCarouselShelfRenderer` y devuelve sus items como `CarouselItem`.
    private static func parseHomeCarousel(from json: [String: Any], sectionTitle: String) -> [CarouselItem] {
        // Título del carrusel
        let header = dig(json, ["header", "musicCarouselShelfBasicHeaderRenderer", "title", "runs"]) as? [[String: Any]] ?? []
        _ = header.first?["text"] as? String  // título, usado para logging/debug

        // Items: contents[] son musicResponsiveListItemRenderer (en "Mixes de canciones")
        // o musicTwoRowItemRenderer (en "Temas relajantes")
        let itemsContent = dig(json, ["contents"]) as? [[String: Any]] ?? []
        var items: [CarouselItem] = []

        for renderer in itemsContent {
            // Determinar el tipo de renderer
            if let twoRow = renderer["musicTwoRowItemRenderer"] as? [String: Any] {
                // Carrusel de "Temas relajantes": musicTwoRowItemRenderer
                let itemTitle = extractTwoRowTitle(from: twoRow)
                let itemSubtitle = extractTwoRowSubtitle(from: twoRow)
                let itemThumb = extractTwoRowThumbnail(from: twoRow)
                let itemType: ItemType = .track  // En home, los items del carrusel "Temas relajantes" son playlists
                let itemBrowseId = extractTwoRowBrowseId(from: twoRow)
                let itemVideoId = extractTwoRowVideoId(from: twoRow)

                items.append(CarouselItem(
                    id: itemVideoId ?? itemBrowseId ?? "",
                    title: itemTitle,
                    subtitle: itemSubtitle,
                    thumbnailURL: itemThumb,
                    type: itemType,
                    browseId: itemBrowseId
                ))
            } else if let listItem = renderer["musicResponsiveListItemRenderer"] as? [String: Any] {
                // Carrusel de "Mixes de canciones": musicResponsiveListItemRenderer
                let itemTitle = extractListItemTitle(from: listItem)
                let itemSubtitle = extractListItemSubtitle(from: listItem)
                let itemThumb = extractListItemThumbnail(from: listItem)
                let itemType: ItemType = .playlist  // En "Mixes de canciones" son mixes/playlists
                let itemBrowseId = extractListItemBrowseId(from: listItem)
                let itemVideoId = extractListItemVideoId(from: listItem)

                items.append(CarouselItem(
                    id: itemVideoId ?? itemBrowseId ?? "",
                    title: itemTitle,
                    subtitle: itemSubtitle,
                    thumbnailURL: itemThumb,
                    type: itemType,
                    browseId: itemBrowseId
                ))
            }
        }

        return items
    }

    // Extractores para musicTwoRowItemRenderer (sección "Temas relajantes")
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
        // Priorizar watchEndpoint.videoId
        dig(twoRow, ["navigationEndpoint", "watchEndpoint", "videoId"]) as? String
    }

    // Extractores para musicResponsiveListItemRenderer (sección "Mixes de canciones")
    private static func extractListItemTitle(from listItem: [String: Any]) -> String {
        // flexColumns[0].musicResponsiveListItemFlexColumnRenderer.text.runs[0].text
        let runs = dig(listItem, [
            "flexColumns", 0, "musicResponsiveListItemFlexColumnRenderer", "text", "runs"
        ]) as? [[String: Any]] ?? []

        return runs.first?["text"] as? String ?? "Sin título"
    }

    private static func extractListItemSubtitle(from listItem: [String: Any]) -> String? {
        // flexColumns[1] suele venir vacío o con artista; flexColumns[2] con álbum/metadato
        // Usamos flexColumns[1] para artista
        let runs = dig(listItem, [
            "flexColumns", 1, "musicResponsiveListItemFlexColumnRenderer", "text", "runs"
        ]) as? [[String: Any]] ?? []

        if let firstRun = runs.first,
            let text = (firstRun["text"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
            !text.isEmpty {
            return text
        }
        return nil
    }

    private static func extractListItemThumbnail(from listItem: [String: Any]) -> URL? {
        let thumbnails = dig(listItem, [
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

    private static func extractListItemBrowseId(from listItem: [String: Any]) -> String? {
        // overlay.musicItemThumbnailOverlayRenderer.content.musicPlayButtonRenderer.playNavigationEndpoint.watchEndpoint.playlistId
        dig(listItem, [
            "overlay", "musicItemThumbnailOverlayRenderer", "content",
            "musicPlayButtonRenderer", "playNavigationEndpoint", "watchEndpoint", "playlistId"
        ]) as? String
    }

    private static func extractListItemVideoId(from listItem: [String: Any]) -> String? {
        // playlistItemData.videoId
        dig(listItem, ["playlistItemData", "videoId"]) as? String
    }

    // Utilidades compartidas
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