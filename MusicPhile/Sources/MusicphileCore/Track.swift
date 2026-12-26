import Foundation

public struct Track: Identifiable, Hashable, Sendable {
    public let id: String          // videoId
    public let title: String
    public let artist: String
    public let thumbnailURL: URL?

    public init(id: String, title: String, artist: String, thumbnailURL: URL?) {
        self.id = id
        self.title = title
        self.artist = artist
        self.thumbnailURL = thumbnailURL
    }
}
