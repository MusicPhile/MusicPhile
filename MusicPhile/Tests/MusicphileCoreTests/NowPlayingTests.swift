import AppKit
import MediaPlayer
import XCTest
@testable import MusicphileCore

final class NowPlayingTests: XCTestCase {
    private let track = Track(
        id: "32J7bZHva9M",
        title: "Da Funk",
        artist: "Daft Punk",
        thumbnailURL: URL(string: "https://example.com/art.jpg")
    )

    func testNowPlayingInfoIsBuiltFromTrackAndPlayingState() {
        let info = NowPlayingInfoBuilder.makeNowPlayingInfo(
            track: track,
            state: .playing,
            position: 12.5,
            duration: 210
        )

        XCTAssertEqual(info[MPMediaItemPropertyTitle] as? String, "Da Funk")
        XCTAssertEqual(info[MPMediaItemPropertyArtist] as? String, "Daft Punk")
        XCTAssertEqual(info[MPMediaItemPropertyPlaybackDuration] as? TimeInterval, 210)
        XCTAssertEqual(info[MPNowPlayingInfoPropertyElapsedPlaybackTime] as? TimeInterval, 12.5)
        XCTAssertEqual(info[MPNowPlayingInfoPropertyPlaybackRate] as? Double, 1.0)
        XCTAssertNil(info[MPMediaItemPropertyArtwork])
    }

    func testPausedStateUsesZeroPlaybackRateAndKeepsPosition() {
        let info = NowPlayingInfoBuilder.makeNowPlayingInfo(
            track: track,
            state: .paused,
            position: 42,
            duration: 210
        )

        XCTAssertEqual(info[MPNowPlayingInfoPropertyPlaybackRate] as? Double, 0.0)
        XCTAssertEqual(info[MPNowPlayingInfoPropertyElapsedPlaybackTime] as? TimeInterval, 42)
        XCTAssertEqual(info[MPMediaItemPropertyTitle] as? String, "Da Funk")
    }

    func testIdleAndFailedStatesProduceEmptyDictionary() {
        XCTAssertTrue(
            NowPlayingInfoBuilder.makeNowPlayingInfo(
                track: track,
                state: .idle,
                position: 10,
                duration: 210
            ).isEmpty
        )
        XCTAssertTrue(
            NowPlayingInfoBuilder.makeNowPlayingInfo(
                track: track,
                state: .failed,
                position: 10,
                duration: 210
            ).isEmpty
        )
    }

    func testTogglePlayPauseAlternatesState() {
        XCTAssertEqual(PlaybackState.playing.toggled(), .paused)
        XCTAssertEqual(PlaybackState.paused.toggled(), .playing)
        XCTAssertEqual(PlaybackState.idle.toggled(), .idle)
        XCTAssertEqual(PlaybackState.failed.toggled(), .failed)
    }

    func testPositionUpdateOnlyContainsElapsedTimeAndPlaybackRate() {
        let update = NowPlayingInfoBuilder.makePositionUpdate(state: .paused, position: 75)

        XCTAssertEqual(update.count, 2)
        XCTAssertEqual(update[MPNowPlayingInfoPropertyElapsedPlaybackTime] as? TimeInterval, 75)
        XCTAssertEqual(update[MPNowPlayingInfoPropertyPlaybackRate] as? Double, 0.0)
        XCTAssertNil(update[MPMediaItemPropertyTitle])
        XCTAssertNil(update[MPMediaItemPropertyArtist])
        XCTAssertNil(update[MPMediaItemPropertyPlaybackDuration])
    }

    func testPositionIsIncludedWhenStateChangesButNotAsFullFrameDictionary() {
        let playing = NowPlayingInfoBuilder.makeNowPlayingInfo(
            track: track,
            state: .playing,
            position: 20,
            duration: 210
        )
        XCTAssertEqual(playing[MPNowPlayingInfoPropertyElapsedPlaybackTime] as? TimeInterval, 20)

        let resumed = NowPlayingInfoBuilder.makePositionUpdate(state: .playing, position: 20)
        XCTAssertEqual(resumed.count, 2)
        XCTAssertEqual(resumed[MPNowPlayingInfoPropertyElapsedPlaybackTime] as? TimeInterval, 20)
        XCTAssertEqual(resumed[MPNowPlayingInfoPropertyPlaybackRate] as? Double, 1.0)
    }

    func testArtworkIsIncludedOnlyWhenProvided() {
        let image = NSImage(size: NSSize(width: 10, height: 10))
        let artwork = MPMediaItemArtwork(boundsSize: image.size) { _ in image }

        let withArtwork = NowPlayingInfoBuilder.makeNowPlayingInfo(
            track: track,
            state: .playing,
            position: 0,
            duration: 100,
            artwork: artwork
        )
        let withoutArtwork = NowPlayingInfoBuilder.makeNowPlayingInfo(
            track: track,
            state: .playing,
            position: 0,
            duration: 100
        )

        XCTAssertNotNil(withArtwork[MPMediaItemPropertyArtwork] as? MPMediaItemArtwork)
        XCTAssertNil(withoutArtwork[MPMediaItemPropertyArtwork])
    }

    func testArtworkResizeCapsAt600AndKeepsAspectRatio() throws {
        let bitmap = try XCTUnwrap(NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: 1200,
            pixelsHigh: 800,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ))
        let data = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))

        let image = try XCTUnwrap(NowPlayingController.resizedImage(from: data, maxDimension: 600))

        XCTAssertEqual(image.size.width, 600)
        XCTAssertEqual(image.size.height, 400)
    }

    func testArtworkResizeIgnoresInvalidData() {
        XCTAssertNil(NowPlayingController.resizedImage(from: Data("no es una imagen".utf8), maxDimension: 600))
    }
}
