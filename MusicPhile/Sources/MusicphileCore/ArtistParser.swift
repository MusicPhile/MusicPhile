import Foundation

public enum ArtistParser {
    /// Parsea la respuesta de /browse de un artista.
    /// El nombre y la descripción se leen de la cabecera (verificado en artist.json).
    /// El browseId se recibe como parámetro porque no aparece en la cabecera.
    public static func parse(from json: [String: Any], browseId: String) -> Artist? {
        guard let name = dig(json, [
            "header", "musicImmersiveHeaderRenderer", "title", "runs", 0, "text"
        ]) as? String, !name.isEmpty else { return nil }

        let header = dig(json, ["header", "musicImmersiveHeaderRenderer"]) as? [String: Any] ?? [:]
        let description = dig(header, ["description", "runs", 0, "text"]) as? String
        let monthlyListeners = dig(header, ["monthlyListenerCount", "runs", 0, "text"]) as? String

        let thumbs = dig(header, [
            "thumbnail", "musicThumbnailRenderer", "thumbnail", "thumbnails"
        ]) as? [[String: Any]] ?? []
        let thumbnailURL = thumbs
            .max { ($0["width"] as? Int ?? 0) < ($1["width"] as? Int ?? 0) }
            .flatMap { $0["url"] as? String }
            .flatMap(URL.init(string:))

        let topSongs = parseTopSongs(from: json)
        let albums = parseAlbums(from: json)

        return Artist(
            id: browseId,
            name: name,
            description: description,
            monthlyListeners: monthlyListeners,
            thumbnailURL: thumbnailURL,
            browseId: browseId,
            topSongs: topSongs,
            albums: albums
        )
    }

    // MARK: - Canciones y carruseles

    /// Ruta verificada en `Fixtures/artist.json`:
    /// `contents.singleColumnBrowseResultsRenderer.tabs[0].tabRenderer.content
    /// .sectionListRenderer.contents[0].musicShelfRenderer.contents[]`
    private static func parseTopSongs(from json: [String: Any]) -> [Track] {
        let shelfContents = dig(json, [
            "contents", "singleColumnBrowseResultsRenderer", "tabs", 0, "tabRenderer",
            "content", "sectionListRenderer", "contents", 0, "musicShelfRenderer", "contents"
        ]) as? [[String: Any]] ?? []

        return shelfContents.compactMap { wrapper in
            guard let renderer = wrapper["musicResponsiveListItemRenderer"] as? [String: Any] else {
                return nil
            }
            return SearchParser.parseItem(renderer)
        }
    }

    /// Lee los carruseles de la misma lista de `contents` y conserva los
    /// `musicTwoRowItemRenderer` que apuntan a un álbum o single (`MPREb_...`).
    private static func parseAlbums(from json: [String: Any]) -> [CarouselItem] {
        let sections = dig(json, [
            "contents", "singleColumnBrowseResultsRenderer", "tabs", 0, "tabRenderer",
            "content", "sectionListRenderer", "contents"
        ]) as? [[String: Any]] ?? []

        var albums: [CarouselItem] = []
        var seen = Set<String>()
        for section in sections {
            guard let carousel = section["musicCarouselShelfRenderer"] as? [String: Any],
                  let contents = carousel["contents"] as? [[String: Any]] else { continue }
            for content in contents {
                guard let renderer = content["musicTwoRowItemRenderer"] as? [String: Any],
                      let item = parseAlbumItem(from: renderer),
                      seen.insert(item.id).inserted else { continue }
                albums.append(item)
            }
        }
        return albums
    }

    private static func parseAlbumItem(from renderer: [String: Any]) -> CarouselItem? {
        let browse = dig(renderer, ["navigationEndpoint", "browseEndpoint"]) as? [String: Any] ?? [:]
        let browseId = (browse["browseId"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let pageType = ((dig(browse, [
            "browseEndpointContextSupportedConfigs",
            "browseEndpointContextMusicConfig", "pageType"
        ]) as? String)?.uppercased()) ?? ""
        guard let browseId, !browseId.isEmpty,
              browseId.hasPrefix("MPREb_") || pageType.contains("ALBUM") else {
            return nil
        }
        guard let title = firstRunText(from: renderer, path: ["title", "runs"]) else {
            return nil
        }
        let subtitleRuns = dig(renderer, ["subtitle", "runs"]) as? [[String: Any]] ?? []
        let subtitleText = subtitleRuns
            .compactMap { $0["text"] as? String }
            .joined()
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let thumbnails = dig(renderer, [
            "thumbnailRenderer", "musicThumbnailRenderer", "thumbnail", "thumbnails"
        ]) as? [[String: Any]] ?? []
        let best = thumbnails.max { lhs, rhs in
            intValue(lhs["width"]) * intValue(lhs["height"])
                < intValue(rhs["width"]) * intValue(rhs["height"])
        }
        let thumbnailURL: URL?
        if let urlString = best?["url"] as? String {
            thumbnailURL = URL(string: urlString)
        } else {
            thumbnailURL = nil
        }
        return CarouselItem(
            id: browseId,
            title: title,
            subtitle: subtitleText.isEmpty ? nil : subtitleText,
            thumbnailURL: thumbnailURL,
            type: .album,
            browseId: browseId
        )
    }

    private static func firstRunText(from container: [String: Any], path: [Any]) -> String? {
        let runs = dig(container, path) as? [[String: Any]] ?? []
        guard let text = runs.first?["text"] as? String else { return nil }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
