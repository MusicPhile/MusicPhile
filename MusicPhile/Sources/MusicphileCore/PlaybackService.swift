import AVFoundation
import Observation

@MainActor
@Observable
public final class PlaybackService {
    public private(set) var queue: PlaybackQueue
    public private(set) var isPlaying = false
    public private(set) var status = "Listo"

    public var nowPlaying: Track? {
        queue.currentEntry?.track
    }

    private let client: InnerTubeClient
    private let player = AVPlayer()
    private var endTask: Task<Void, Never>?
    private var resolveTask: Task<URL, any Error>?
    private var radioTask: Task<Void, Never>?
    private var playGeneration = 0
    private var radioGeneration = 0
    private var radioSourceEntryID: UUID?

    public init(client: InnerTubeClient, queue: PlaybackQueue = PlaybackQueue()) {
        self.client = client
        self.queue = queue
    }

    // MARK: - Reproducción

    public func play(_ track: Track) async {
        await play([track], startingAt: 0)
    }

    public func play(_ track: Track, in context: [Track]) async {
        let tracks = context.isEmpty ? [track] : context
        let index = tracks.firstIndex(where: { $0.id == track.id }) ?? 0
        await play(tracks, startingAt: index)
    }

    public func play(_ tracks: [Track], startingAt index: Int) async {
        guard !tracks.isEmpty else { return }
        queue.startContext(tracks, startingAt: index)
        invalidateRadioRequest()
        await playCurrentEntry()
    }

    public func playEntry(_ entry: QueueEntry) async {
        await playEntry(id: entry.id)
    }

    public func playEntry(id: UUID) async {
        guard let index = queue.entries.firstIndex(where: { $0.id == id }) else { return }
        let changesContext = queue.entries[index].section == .autoplay
        if changesContext {
            invalidateRadioRequest()
        }
        _ = queue.selectEntry(at: index)
        await playCurrentEntry()
    }

    public func playNext(_ track: Track) {
        queue.playNext(track)
    }

    public func addToQueue(_ track: Track) {
        queue.addToQueue(track)
    }

    public func togglePlayPause() {
        if isPlaying {
            player.pause()
            isPlaying = false
        } else if player.currentItem != nil {
            player.play()
            isPlaying = true
        }
    }

    public func toggleShuffle() {
        queue.toggleShuffle()
    }

    public func cycleRepeatMode() {
        queue.cycleRepeatMode()
    }

    public func next() async {
        guard queue.next() != nil else {
            stopAtEndOfQueue()
            return
        }
        await playCurrentEntry()
    }

    public func previous() async {
        let seconds = player.currentTime().seconds
        let currentTime = seconds.isFinite ? seconds : 0

        if Self.previousAction(currentTime: currentTime) == .previousTrack,
           queue.previous() != nil {
            await playCurrentEntry()
            return
        }

        restartCurrentTrack()
    }

    // MARK: - Integración con la cola

    nonisolated static func previousAction(currentTime: TimeInterval) -> PreviousAction {
        currentTime <= 3 ? .previousTrack : .restartCurrent
    }

    enum PreviousAction: Equatable {
        case previousTrack
        case restartCurrent
    }

    private func playCurrentEntry() async {
        guard let entry = queue.currentEntry else {
            resolveTask?.cancel()
            resolveTask = nil
            invalidateRadioRequest()
            stopAtEndOfQueue()
            status = "Cola vacía"
            return
        }

        if let radioSourceEntryID, radioSourceEntryID != entry.id {
            invalidateRadioRequest()
        }

        playGeneration += 1
        let generation = playGeneration
        resolveTask?.cancel()
        endTask?.cancel()
        endTask = nil

        let client = self.client
        let trackID = entry.track.id
        let task = Task { try await client.streamURL(for: trackID) }
        resolveTask = task
        status = "Resolviendo audio…"

        do {
            let url = try await task.value
            guard generation == playGeneration, queue.currentEntry?.id == entry.id else { return }
            resolveTask = nil
            let item = AVPlayerItem(url: url)
            player.replaceCurrentItem(with: item)
            player.play()
            isPlaying = true
            status = "Reproduciendo"
            observeEnd(of: item)
            requestRadioIfNeeded()
        } catch {
            guard generation == playGeneration else { return }
            if Task.isCancelled || (error as? URLError)?.code == .cancelled {
                return
            }
            resolveTask = nil
            isPlaying = false
            status = "Error al resolver: \(error.localizedDescription)"
        }
    }

    private func observeEnd(of item: AVPlayerItem) {
        endTask?.cancel()
        endTask = Task { [weak self] in
            let notifications = NotificationCenter.default.notifications(
                named: AVPlayerItem.didPlayToEndTimeNotification,
                object: item
            )
            for await _ in notifications {
                guard !Task.isCancelled else { return }
                await self?.trackDidEnd(for: item)
                return
            }
        }
    }

    private func trackDidEnd(for item: AVPlayerItem) async {
        guard player.currentItem === item else { return }
        guard queue.next() != nil else {
            stopAtEndOfQueue()
            return
        }
        await playCurrentEntry()
    }

    private func stopAtEndOfQueue() {
        playGeneration += 1
        resolveTask?.cancel()
        resolveTask = nil
        endTask?.cancel()
        endTask = nil
        invalidateRadioRequest()
        player.pause()
        isPlaying = false
        status = "Fin de la cola"
    }

    private func restartCurrentTrack() {
        guard queue.currentEntry != nil, player.currentItem != nil else { return }
        player.seek(to: .zero)
        player.play()
        isPlaying = true
        status = "Reproduciendo"
    }

    // MARK: - Radio / autoplay

    private func requestRadioIfNeeded() {
        guard let current = queue.currentEntry else { return }

        if let radioSourceEntryID, radioSourceEntryID != current.id {
            invalidateRadioRequest()
        }

        guard queue.entriesAfterCurrentCount < 2 else { return }
        guard radioTask == nil else { return }

        let generation = radioGeneration
        let sourceEntryID = current.id
        let sourceVideoID = current.track.id
        radioSourceEntryID = sourceEntryID
        let client = self.client

        radioTask = Task { [weak self] in
            do {
                let tracks = try await client.radio(for: sourceVideoID)
                guard !Task.isCancelled else { return }
                self?.finishRadio(
                    tracks,
                    generation: generation,
                    sourceEntryID: sourceEntryID,
                    sourceVideoID: sourceVideoID
                )
            } catch {
                self?.finishRadio(
                    nil,
                    generation: generation,
                    sourceEntryID: sourceEntryID,
                    sourceVideoID: sourceVideoID
                )
            }
        }
    }

    private func finishRadio(
        _ tracks: [Track]?,
        generation: Int,
        sourceEntryID: UUID,
        sourceVideoID: String
    ) {
        guard generation == radioGeneration, radioSourceEntryID == sourceEntryID else { return }
        radioTask = nil
        guard let tracks, !tracks.isEmpty else { return }

        let filtered = tracks.filter { $0.id != sourceVideoID }
        guard !filtered.isEmpty else { return }
        queue.addToAutoplay(filtered)
    }

    private func invalidateRadioRequest() {
        radioGeneration += 1
        radioTask?.cancel()
        radioTask = nil
        radioSourceEntryID = nil
    }
}
