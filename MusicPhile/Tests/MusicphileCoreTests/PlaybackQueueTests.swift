import XCTest
@testable import MusicphileCore

final class PlaybackQueueTests: XCTestCase {
    private func makeTrack(_ id: String, title: String? = nil) -> Track {
        Track(
            id: id,
            title: title ?? "Track \(id)",
            artist: "Artist \(id)",
            thumbnailURL: nil
        )
    }

    private func makeQueue(
        context: [Track],
        startingAt index: Int = 0,
        user: [Track] = [],
        autoplay: [Track] = []
    ) -> PlaybackQueue {
        var queue = PlaybackQueue()
        queue.startContext(context, startingAt: index)
        for track in user {
            queue.addToQueue(track)
        }
        queue.addToAutoplay(autoplay)
        return queue
    }

    // Regla 1
    func testStartingContextFromMiddleKeepsPreviousTracks() {
        let tracks = [makeTrack("a"), makeTrack("b"), makeTrack("c"), makeTrack("d")]
        var queue = PlaybackQueue()

        queue.startContext(tracks, startingAt: 2)

        XCTAssertEqual(queue.entries.map(\.track.id), ["a", "b", "c", "d"])
        XCTAssertEqual(queue.currentIndex, 2)
        XCTAssertEqual(queue.currentTrack?.id, "c")

        let previous = queue.previous()
        XCTAssertEqual(previous?.track.id, "b")
        XCTAssertEqual(queue.currentIndex, 1)
    }

    // Regla 2
    func testPlayNextInsertsAtStartOfUserSection() {
        var queue = makeQueue(context: [makeTrack("a"), makeTrack("b")])
        queue.playNext(makeTrack("x"))
        queue.playNext(makeTrack("y"))

        XCTAssertEqual(queue.entries.map(\.section), [.context, .context, .user, .user])
        XCTAssertEqual(queue.entries.filter { $0.section == .user }.map(\.track.id), ["y", "x"])
        XCTAssertEqual(queue.currentTrack?.id, "a")
    }

    // Regla 3
    func testAddToQueueInsertsAtEndOfUserSection() {
        var queue = makeQueue(context: [makeTrack("a")])
        queue.addToQueue(makeTrack("x"))
        queue.addToQueue(makeTrack("y"))
        queue.playNext(makeTrack("z"))

        XCTAssertEqual(queue.entries.filter { $0.section == .user }.map(\.track.id), ["z", "x", "y"])
        XCTAssertEqual(queue.currentTrack?.id, "a")
    }

    // Regla 4
    func testUserSectionAlwaysPrecedesAutoplay() {
        var queue = makeQueue(
            context: [makeTrack("a"), makeTrack("b")],
            autoplay: [makeTrack("auto1"), makeTrack("auto2")]
        )
        queue.addToQueue(makeTrack("user1"))
        queue.playNext(makeTrack("user2"))
        queue.addToAutoplay([makeTrack("auto3")])

        XCTAssertEqual(
            queue.entries.map(\.section),
            [.context, .context, .user, .user, .autoplay, .autoplay, .autoplay]
        )
        XCTAssertEqual(queue.entries.map(\.track.id), ["a", "b", "user2", "user1", "auto1", "auto2", "auto3"])
    }

    // Regla 5
    func testChangingContextPreservesUserSection() {
        var queue = makeQueue(
            context: [makeTrack("a"), makeTrack("b")],
            user: [makeTrack("u1"), makeTrack("u2")],
            autoplay: [makeTrack("auto1")]
        )
        let userIDs = queue.entries.filter { $0.section == .user }.map(\.id)

        queue.startContext([makeTrack("x"), makeTrack("y"), makeTrack("z")], startingAt: 1)

        XCTAssertEqual(queue.entries.filter { $0.section == .context }.map(\.track.id), ["x", "y", "z"])
        XCTAssertEqual(queue.entries.filter { $0.section == .user }.map(\.id), userIDs)
        XCTAssertTrue(queue.entries.filter { $0.section == .autoplay }.isEmpty)
        XCTAssertEqual(queue.currentTrack?.id, "y")
    }

    // Regla 6
    func testJumpingToAutoplayTrackMakesItNewContextAndReplacesRemainingAutoplay() {
        var queue = makeQueue(
            context: [makeTrack("a"), makeTrack("b")],
            startingAt: 0,
            user: [makeTrack("u1")],
            autoplay: [makeTrack("auto1"), makeTrack("auto2"), makeTrack("auto3")]
        )
        let auto2Index = queue.entries.firstIndex { $0.track.id == "auto2" }
        let index = auto2Index ?? -1

        let selected = queue.selectEntry(at: index)

        XCTAssertEqual(selected?.track.id, "auto2")
        XCTAssertEqual(querySections(queue), [.context, .user])
        XCTAssertEqual(queue.entries.map(\.track.id), ["auto2", "u1"])
        XCTAssertEqual(queue.entries.first?.section, .context)
        XCTAssertEqual(queue.currentIndex, 0)
        XCTAssertEqual(queue.currentTrack?.id, "auto2")
    }

    // Regla 7
    func testShuffleOnlyReordersContextAndAutoplayWithoutMixingUser() {
        var queue = makeQueue(
            context: [makeTrack("a"), makeTrack("b"), makeTrack("c"), makeTrack("d")],
            startingAt: 2,
            user: [makeTrack("u1"), makeTrack("u2"), makeTrack("u3")],
            autoplay: [makeTrack("auto1"), makeTrack("auto2"), makeTrack("auto3"), makeTrack("auto4")]
        )
        let currentID = queue.currentEntry?.id
        let userIDs = queue.entries.filter { $0.section == .user }.map(\.id)
        let contextIDs = Set(queue.entries.filter { $0.section == .context }.map(\.id))
        let autoplayIDs = Set(queue.entries.filter { $0.section == .autoplay }.map(\.id))

        queue.toggleShuffle()

        XCTAssertTrue(queue.isShuffled)
        XCTAssertEqual(
            queue.entries.map(\.section),
            [.context, .context, .context, .context, .user, .user, .user, .autoplay, .autoplay, .autoplay, .autoplay]
        )
        XCTAssertEqual(queue.entries.filter { $0.section == .user }.map(\.id), userIDs)
        XCTAssertEqual(Set(queue.entries.filter { $0.section == .context }.map(\.id)), contextIDs)
        XCTAssertEqual(Set(queue.entries.filter { $0.section == .autoplay }.map(\.id)), autoplayIDs)
        XCTAssertEqual(queue.currentEntry?.id, currentID)
        XCTAssertEqual(queue.currentTrack?.id, "c")
    }

    // Regla 8
    func testDisablingShuffleRestoresOriginalIndexOrder() {
        let contextEntries = [
            QueueEntry(track: makeTrack("c"), section: .context, originalIndex: 2),
            QueueEntry(track: makeTrack("a"), section: .context, originalIndex: 0),
            QueueEntry(track: makeTrack("b"), section: .context, originalIndex: 1)
        ]
        let userEntries = [
            QueueEntry(track: makeTrack("u1"), section: .user, originalIndex: 0),
            QueueEntry(track: makeTrack("u2"), section: .user, originalIndex: 1)
        ]
        let autoplayEntries = [
            QueueEntry(track: makeTrack("auto2"), section: .autoplay, originalIndex: 1),
            QueueEntry(track: makeTrack("auto1"), section: .autoplay, originalIndex: 0)
        ]
        var queue = PlaybackQueue(
            entries: contextEntries + userEntries + autoplayEntries,
            currentIndex: 1,
            isShuffled: true,
            repeatMode: .off
        )
        let currentID = queue.currentEntry?.id

        queue.setShuffle(false)

        XCTAssertFalse(queue.isShuffled)
        XCTAssertEqual(queue.entries.filter { $0.section == .context }.map(\.track.id), ["a", "b", "c"])
        XCTAssertEqual(queue.entries.filter { $0.section == .user }.map(\.track.id), ["u1", "u2"])
        XCTAssertEqual(queue.entries.filter { $0.section == .autoplay }.map(\.track.id), ["auto1", "auto2"])
        XCTAssertEqual(queue.currentEntry?.id, currentID)
    }

    // Regla 9
    func testNextRespectsRepeatOneAllAndOff() {
        let tracks = [makeTrack("a"), makeTrack("b")]

        var repeatOne = makeQueue(context: tracks, startingAt: 1)
        repeatOne.repeatMode = .one
        XCTAssertEqual(repeatOne.next()?.track.id, "b")
        XCTAssertEqual(repeatOne.currentIndex, 1)

        var repeatAll = makeQueue(context: tracks, startingAt: 1)
        repeatAll.repeatMode = .all
        XCTAssertEqual(repeatAll.next()?.track.id, "a")
        XCTAssertEqual(repeatAll.currentIndex, 0)

        var repeatOff = makeQueue(context: tracks, startingAt: 1)
        repeatOff.repeatMode = .off
        XCTAssertNil(repeatOff.next())
        XCTAssertEqual(repeatOff.currentIndex, 1)
    }

    // Regla 10
    func testPreviousDecisionUsesFirstThreeSeconds() {
        XCTAssertEqual(PlaybackService.previousAction(currentTime: 0), .previousTrack)
        XCTAssertEqual(PlaybackService.previousAction(currentTime: 2.99), .previousTrack)
        XCTAssertEqual(PlaybackService.previousAction(currentTime: 3), .previousTrack)
        XCTAssertEqual(PlaybackService.previousAction(currentTime: 3.01), .restartCurrent)
    }

    func testQueuePreviousMovesBackWithinQueue() {
        let tracks = [makeTrack("a"), makeTrack("b"), makeTrack("c")]
        var queue = makeQueue(context: tracks, startingAt: 2)

        XCTAssertEqual(queue.previous()?.track.id, "b")
        XCTAssertEqual(queue.currentIndex, 1)
        XCTAssertEqual(queue.previous()?.track.id, "a")
        XCTAssertNil(queue.previous())
        XCTAssertEqual(queue.currentIndex, 0)
    }

    func testRepeatModeCycleAndPreviousWrapWithRepeatAll() {
        var queue = makeQueue(context: [makeTrack("a"), makeTrack("b")], startingAt: 0)

        XCTAssertEqual(queue.repeatMode, .off)
        queue.cycleRepeatMode()
        XCTAssertEqual(queue.repeatMode, .all)
        queue.cycleRepeatMode()
        XCTAssertEqual(queue.repeatMode, .one)
        queue.cycleRepeatMode()
        XCTAssertEqual(queue.repeatMode, .off)

        queue.repeatMode = .all
        XCTAssertEqual(queue.previous()?.track.id, "b")
        XCTAssertEqual(queue.currentIndex, 1)
    }

    private func querySections(_ queue: PlaybackQueue) -> [QueueSection] {
        var sections: [QueueSection] = []
        for entry in queue.entries where sections.last != entry.section {
            sections.append(entry.section)
        }
        return sections
    }
}
