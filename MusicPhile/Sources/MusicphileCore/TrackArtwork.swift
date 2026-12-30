import Foundation

extension Track {
    /// Miniatura pública del video: sirve de respaldo cuando la respuesta no trae
    /// `thumbnailURL`. Es una URL de YouTube sin cookies ni tokens.
    ///
    /// - Devuelve: `thumbnailURL` si existe; si no, la miniatura de `i.ytimg.com`
    ///   construida con el `videoId`; `nil` solo si el id está vacío.
    public var resolvedThumbnailURL: URL? {
        if let thumbnailURL {
            return thumbnailURL
        }
        let trimmed = id.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return URL(string: "https://i.ytimg.com/vi/\(trimmed)/hqdefault.jpg")
    }
}
