import Foundation
import XCTest
@testable import MusicphileCore

final class CompatibilityHelpersTests: XCTestCase {
    func testTrackResolvedThumbnailUsesProvidedURL() {
        let url = URL(string: "https://example.com/cover.jpg")
        let track = Track(id: "abc123", title: "Song", artist: "Artist", thumbnailURL: url)
        XCTAssertEqual(track.resolvedThumbnailURL, url)
    }

    func testTrackResolvedThumbnailFallsBackToYouTube() {
        let track = Track(id: "dQw4w9WgXcQ", title: "Song", artist: "Artist", thumbnailURL: nil)
        XCTAssertEqual(
            track.resolvedThumbnailURL?.absoluteString,
            "https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg"
        )
    }

    func testTrackResolvedThumbnailNilWhenEmptyID() {
        let track = Track(id: "   ", title: "Song", artist: "Artist", thumbnailURL: nil)
        XCTAssertNil(track.resolvedThumbnailURL)
    }

    @MainActor
    func testUserPlaylistAddAndRemoveWithoutDuplicates() {
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("playlists-test-\(UUID().uuidString).json")
        let store = UserPlaylistStore(fileURL: tempURL)
        guard let playlist = store.createPlaylist(name: "Favoritas") else {
            return XCTFail("No se pudo crear la playlist")
        }

        let track = Track(id: "t1", title: "Uno", artist: "Artista", thumbnailURL: nil)
        store.addTrack(track, to: playlist.id)
        store.addTrack(track, to: playlist.id) // duplicado ignorado
        XCTAssertEqual(store.playlists.first?.tracks.count, 1)

        store.removeTrack(track.id, from: playlist.id)
        XCTAssertEqual(store.playlists.first?.tracks.count, 0)
    }

    func testDominantColorMathClampedHSB() {
        let low = DominantColorMath.clampedHSB(hue: 0.2, saturation: 0.1, brightness: 0.1)
        XCTAssertEqual(low.saturation, 0.35, accuracy: 0.0001)
        XCTAssertEqual(low.brightness, 0.35, accuracy: 0.0001)

        let high = DominantColorMath.clampedHSB(hue: 0.6, saturation: 0.8, brightness: 0.99)
        XCTAssertEqual(high.saturation, 0.8, accuracy: 0.0001)
        XCTAssertEqual(high.brightness, 0.85, accuracy: 0.0001)

        let mid = DominantColorMath.clampedHSB(hue: 0.5, saturation: 0.5, brightness: 0.6)
        XCTAssertEqual(mid.saturation, 0.5, accuracy: 0.0001)
        XCTAssertEqual(mid.brightness, 0.6, accuracy: 0.0001)
    }
}
