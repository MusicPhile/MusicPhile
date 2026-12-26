import Testing
import Foundation
@testable import MusicphileCore

@Test func albumParserReturnsTracks() throws {
    let url = try #require(Bundle.module.url(forResource: "album", withExtension: "json", subdirectory: "Fixtures"))
    let data = try Data(contentsOf: url)
    let json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    let album = try #require(AlbumParser.parse(from: json))
    let tracks = try #require(album.tracks)
    #expect(!tracks.isEmpty)
}
