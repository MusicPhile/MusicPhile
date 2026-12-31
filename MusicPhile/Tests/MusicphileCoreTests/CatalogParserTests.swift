import Testing
import Foundation
@testable import MusicphileCore

@Test func albumParserReturnsTracks() throws {
    let url = try #require(Bundle.module.url(forResource: "album", withExtension: "json", subdirectory: "Fixtures"))
    let data = try Data(contentsOf: url)
    let json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    let album = try #require(AlbumParser.parse(from: json, browseId: "MPREb_7ltM34kr0mH"))
    let tracks = try #require(album.tracks)
    #expect(!tracks.isEmpty)
}

@Test func albumParserReadsHeaderFromFixture() throws {
    let url = try #require(Bundle.module.url(forResource: "album", withExtension: "json", subdirectory: "Fixtures"))
    let data = try Data(contentsOf: url)
    let json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    let album = try #require(AlbumParser.parse(from: json, browseId: "MPREb_7ltM34kr0mH"))
    // Valores verificados directamente en album.json:
    // title.runs[0] = "Discovery", straplineTextOne.runs[0] = "Daft Punk",
    // subtitle.runs = ["Álbum", " • ", "2001"], secondSubtitle.runs[0] = "14 canciones".
    #expect(album.title == "Discovery")
    #expect(album.artist == "Daft Punk")
    #expect(album.year == "2001")
    #expect(album.trackCount == 14)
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
    let sections = HomeParser.parseAll(from: json)
    let section = try #require(sections.first)
    #expect(!section.title.isEmpty)
    #expect(!section.items.isEmpty)
    #expect(!sections.contains { $0.title == "Mixes de canciones" })
}
