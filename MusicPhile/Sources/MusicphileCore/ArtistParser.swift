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

        return Artist(
            id: browseId,
            name: name,
            description: description,
            monthlyListeners: monthlyListeners,
            thumbnailURL: thumbnailURL,
            browseId: browseId
        )
    }
}
