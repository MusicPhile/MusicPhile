import Foundation

/// Parser para respuestas de `/browse` de inicio (perfil `WEB_REMIX`).
/// Extrae las secciones de la pantalla principal: carruseles y shelves.
public enum HomeParser {
    /// Intenta parsear un diccionario JSON de respuesta de inicio.
    /// - Parameter json: El objeto JSON completo de la respuesta `/browse`.
    /// - Returns: Una sección `HomeSection` con los datos extraídos, o `nil` si la estructura no es la esperada.
    public static func parse(from json: [String: Any]) -> HomeSection? {
        // Secciones: contents.singleColumnBrowseResultsRenderer.tabs[0].tabRenderer
        //   .content.sectionListRenderer.contents
        // La primera sección es un musicCarouselShelfRenderer; la tercera es
        // musicTastebuilderShelfRenderer (onboarding, ignorada).
        guard let contents = json["contents"] as? [String: Any],
            let sections = dig(contents, [
                "singleColumnBrowseResultsRenderer", "tabs", 0, "tabRenderer", "content",
                "sectionListRenderer", "contents"
            ]) as? [[String: Any]],
            let firstSection = sections.first,
            let carousel = firstSection["musicCarouselShelfRenderer"] as? [String: Any] else { return nil }

        // Título de la sección:
        // header.musicCarouselShelfBasicHeaderRenderer.title.runs[0].text
        let titleRuns = dig(carousel, [
            "header", "musicCarouselShelfBasicHeaderRenderer", "title", "runs"
        ]) as? [[String: Any]] ?? []
        guard let rawTitle = titleRuns.first?["text"] as? String else { return nil }
        let title = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return nil }

        // Descarta la sección de mezclas de Inicio ("Mixes de canciones"):
        // sus items no traen browseId ni videoId utilizable, así que no se
        // pueden reproducir ni abrir como playlist desde InnerTube. Se omite
        // la sección completa en lugar de mostrar celdas sin acción.
        guard title != "Mixes de canciones" else { return nil }

        // Items del carrusel. Si contents está vacío, la sección se devuelve con
        // items vacíos (no nil). Los items sin título se omiten (skipped).
        let itemsContent = carousel["contents"] as? [[String: Any]] ?? []
        var items: [CarouselItem] = []
        for renderer in itemsContent {
            if let item = parseCarouselItem(from: renderer) {
                items.append(item)
            }
        }

        // El ID de sección se deduce del título cuando coincide con uno conocido.
        let sectionID = HomeSectionID.allCases.first { $0.title == title } ?? .mixesDeCanciones

        return HomeSection(
            id: sectionID,
            title: title,
            items: items
        )
    }

    // MARK: - Items del carrusel

    /// Construye un `CarouselItem` desde el renderer de un item del carrusel.
    /// Soporta `musicTwoRowItemRenderer` (p. ej. "Temas relajantes") y
    /// `musicResponsiveListItemRenderer` (p. ej. "Mixes de canciones").
    /// Devuelve `nil` si el item no tiene título: se cuenta como omitido (skipped)
    /// y no se devuelve un item vacío.
    private static func parseCarouselItem(from renderer: [String: Any]) -> CarouselItem? {
        if let twoRow = renderer["musicTwoRowItemRenderer"] as? [String: Any] {
            guard let itemTitle = extractTwoRowTitle(from: twoRow) else { return nil }
            let browseId = extractTwoRowBrowseId(from: twoRow)
            let videoId = extractTwoRowVideoId(from: twoRow)
            return CarouselItem(
                id: videoId ?? browseId ?? "",
                title: itemTitle,
                subtitle: extractTwoRowSubtitle(from: twoRow),
                thumbnailURL: extractTwoRowThumbnail(from: twoRow),
                type: itemType(forBrowseId: browseId, videoId: videoId),
                browseId: browseId
            )
        }
        if let listItem = renderer["musicResponsiveListItemRenderer"] as? [String: Any] {
            guard let itemTitle = extractListItemTitle(from: listItem) else { return nil }
            let browseId = extractListItemBrowseId(from: listItem)
            let videoId = extractListItemVideoId(from: listItem)
            return CarouselItem(
                id: videoId ?? browseId ?? "",
                title: itemTitle,
                subtitle: extractListItemSubtitle(from: listItem),
                thumbnailURL: extractListItemThumbnail(from: listItem),
                type: itemType(forBrowseId: browseId, videoId: videoId),
                browseId: browseId
            )
        }
        return nil
    }

    /// Deduce el tipo del item a partir de su browseId o videoId.
    private static func itemType(forBrowseId browseId: String?, videoId: String?) -> ItemType {
        if let browseId = browseId {
            if browseId.hasPrefix("MPREb_") { return .album }
            if browseId.hasPrefix("VL") || browseId.hasPrefix("RD") || browseId.hasPrefix("OLAK") {
                return .playlist
            }
        }
        return videoId != nil ? .track : .playlist
    }

    // Extractores para musicTwoRowItemRenderer
    /// Devuelve `nil` si el item no tiene título (se cuenta como omitido).
    private static func extractTwoRowTitle(from twoRow: [String: Any]) -> String? {
        let title = dig(twoRow, ["title", "runs"]) as? [[String: Any]] ?? []
        guard let text = title.first?["text"] as? String else { return nil }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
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

    // Extractores para musicResponsiveListItemRenderer
    /// Devuelve `nil` si el item no tiene título (se cuenta como omitido).
    private static func extractListItemTitle(from listItem: [String: Any]) -> String? {
        // flexColumns[0].musicResponsiveListItemFlexColumnRenderer.text.runs[0].text
        let runs = dig(listItem, [
            "flexColumns", 0, "musicResponsiveListItemFlexColumnRenderer", "text", "runs"
        ]) as? [[String: Any]] ?? []

        guard let text = runs.first?["text"] as? String else { return nil }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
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