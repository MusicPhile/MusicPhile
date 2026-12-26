import XCTest
@testable import MusicphileCore

final class SearchParserTests: XCTestCase {
    private func loadFixture(_ name: String) throws -> [String: Any] {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures")
            .appendingPathComponent("\(name).json")
        let data = try Data(contentsOf: url)
        let object = try JSONSerialization.jsonObject(with: data)
        return try XCTUnwrap(object as? [String: Any])
    }

    func testFindAllRecursesThroughNestedContainers() {
        let json: [String: Any] = [
            "a": [
                "target": ["value": 1],
                "nested": [
                    ["target": ["value": 2]],
                    ["other": [["target": ["value": 3]]]]
                ]
            ]
        ]
        let matches = findAll(key: "target", in: json).compactMap { $0 as? [String: Any] }
        XCTAssertEqual(matches.count, 3)
    }

    func testSearchFixtureProducesValidTracks() throws {
        let json = try loadFixture("search")
        let result = SearchParser.tracks(from: json)

        XCTAssertGreaterThanOrEqual(result.tracks.count, 1)
        XCTAssertGreaterThanOrEqual(result.skipped, 1)
    }

    func testNoTrackHasEmptyId() throws {
        let json = try loadFixture("search")
        let result = SearchParser.tracks(from: json)

        for track in result.tracks {
            XCTAssertFalse(track.id.isEmpty, "El track '\(track.title)' tiene id vacío")
        }
    }

    func testNoTrackHasEmptyTitle() throws {
        let json = try loadFixture("search")
        let result = SearchParser.tracks(from: json)

        for track in result.tracks {
            XCTAssertFalse(track.title.isEmpty, "El track con id '\(track.id)' tiene título vacío")
        }
    }

    func testArtistIsNotSeparatorOrMetadataLabel() throws {
        let json = try loadFixture("search")
        let result = SearchParser.tracks(from: json)
        let daFunk = try XCTUnwrap(result.tracks.first { $0.title == "Da Funk" })

        XCTAssertEqual(daFunk.id, "32J7bZHva9M")
        XCTAssertEqual(daFunk.artist, "Daft Punk")
        XCTAssertNotNil(daFunk.thumbnailURL)
        for track in result.tracks {
            XCTAssertNotEqual(track.artist.trimmingCharacters(in: .whitespaces), "•")
        }
    }

    func testPlayerFixtureSelectsHighestBitrateAudioMP4() throws {
        let json = try loadFixture("player")
        let url = try StreamSelector.bestAudioURL(from: json)

        XCTAssertEqual(url.host, "rr2---sn-upbvbu-b05d.googlevideo.com")
        XCTAssertTrue(url.absoluteString.contains("itag=140"))
    }

    func testResolvedStreamUsesPlayerDurationInsteadOfInflatedAssetDuration() throws {
        let json = try loadFixture("player")
        let stream = try InnerTubeClient.resolvedStream(from: json)

        XCTAssertEqual(stream.itag, 140)
        XCTAssertEqual(try XCTUnwrap(stream.duration), 164.381, accuracy: 0.0001)
    }

    func testResolvedStreamFallsBackToVideoLengthSeconds() throws {
        var json = try loadFixture("player")
        var streaming = try XCTUnwrap(json["streamingData"] as? [String: Any])
        var adaptive = try XCTUnwrap(streaming["adaptiveFormats"] as? [[String: Any]])
        for index in adaptive.indices {
            adaptive[index].removeValue(forKey: "approxDurationMs")
        }
        streaming["adaptiveFormats"] = adaptive
        json["streamingData"] = streaming

        let stream = try InnerTubeClient.resolvedStream(from: json)

        XCTAssertEqual(stream.duration, 164)
    }

    func testPlayerFixtureThrowsNoStreamingDataWhenMissing() {
        XCTAssertThrowsError(try StreamSelector.bestAudioURL(from: [:])) { error in
            XCTAssertEqual(error as? MusicphileError, .unexpectedResponse)
        }
    }

    func testStreamSelectorThrowsCipheredStream() {
        let json: [String: Any] = [
            "streamingData": [
                "adaptiveFormats": [
                    [
                        "mimeType": "audio/mp4; codecs=\"mp4a.40.2\"",
                        "bitrate": 128000,
                        "signatureCipher": "s=REDACTED&url=https%3A%2F%2Fexample.com"
                    ]
                ]
            ]
        ]

        XCTAssertThrowsError(try StreamSelector.bestAudioURL(from: json)) { error in
            XCTAssertEqual(error as? MusicphileError, .cipheredStream)
        }
    }

    func testStreamSelectorThrowsNoAudioFormatForNonMP4Audio() {
        let json: [String: Any] = [
            "streamingData": [
                "adaptiveFormats": [
                    [
                        "mimeType": "audio/webm; codecs=\"opus\"",
                        "bitrate": 160000,
                        "url": "https://example.com/audio.webm"
                    ]
                ]
            ]
        ]

        XCTAssertThrowsError(try StreamSelector.bestAudioURL(from: json)) { error in
            XCTAssertEqual(error as? MusicphileError, .noAudioStream)
        }
    }

    func testInnerTubeErrorDescriptionsAreSpanish() {
        XCTAssertTrue(InnerTubeError.http(403).localizedDescription.contains("403"))
        XCTAssertFalse(InnerTubeError.cipheredStream.localizedDescription.isEmpty)
        XCTAssertTrue(InnerTubeError.apiError("prueba").localizedDescription.contains("prueba"))
    }
}
