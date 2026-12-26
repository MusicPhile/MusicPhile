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
@Test func playlistParserReturnsTracks() throws {
    let url = try #require(Bundle.module.url(forResource: "playlist", withExtension: "json", subdirectory: "Fixtures"))
    let data = try Data(contentsOf: url)
    let json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    let playlist = try #require(PlaylistParser.parse(from: json))
    #expect(!playlist.title.isEmpty)
    #expect((playlist.trackCount ?? 0) > 0)
}

@Test func homeParserReturnsFirstSection() throws {
    let url = try #require(Bundle.module.url(forResource: "home", withExtension: "json", subdirectory: "Fixtures"))
    let data = try Data(contentsOf: url)
    let json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    let section = try #require(HomeParser.parse(from: json))
    #expect(!section.title.isEmpty)
    #expect(!section.items.isEmpty)
}
