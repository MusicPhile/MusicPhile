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

@Test func artistParserReadsNameFromHeader() throws {
    let url = try #require(Bundle.module.url(forResource: "artist", withExtension: "json", subdirectory: "Fixtures"))
    let data = try Data(contentsOf: url)
    let json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    let artist = try #require(ArtistParser.parse(from: json, browseId: "UCRr1xG_2WIDs18a6cIiCxeA"))
    #expect(artist.name == "Daft Punk")
    #expect(!artist.id.isEmpty)
}
