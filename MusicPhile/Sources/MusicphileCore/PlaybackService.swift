import AVFoundation
import Observation

@MainActor
@Observable
public final class PlaybackService {
    public private(set) var queue: PlaybackQueue
    public private(set) var playbackState: PlaybackState = .idle
    public private(set) var status = "Listo"

    public var nowPlayingController: NowPlayingController? {
        didSet {
            publishNowPlaying()
        }
    }

    public var isPlaying: Bool {
        playbackState == .playing
    }

    public var nowPlaying: Track? {
        queue.currentEntry?.track
    }

    public var currentTime: TimeInterval {
        let seconds = player.currentTime().seconds
        return seconds.isFinite && seconds >= 0 ? seconds : 0
    }

    public var duration: TimeInterval {
        if trackDuration > 0 {
            return trackDuration
        }
        if let itemSeconds = Self.seconds(from: player.currentItem?.duration ?? .invalid),
           itemSeconds > 0 {
            return itemSeconds
        }
        return 0
    }

    private let client: InnerTubeClient
    private let player = AVPlayer()
    private var endTask: Task<Void, Never>?
    private var resolveTask: Task<ResolvedAudioStream, any Error>?
    private var radioTask: Task<Void, Never>?
    private var durationTask: Task<Void, Never>?
    private var playGeneration = 0
    private var radioGeneration = 0
    private var radioSourceEntryID: UUID?
    private var trackDuration: TimeInterval = 0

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

    public func play() {
        switch playbackState {
        case .playing:
            return
        case .paused:
            player.play()
            playbackState = .playing
            publishNowPlaying()
        case .idle, .failed:
            guard queue.currentEntry != nil else { return }
            Task { [weak self] in
                await self?.playCurrentEntry()
            }
        }
    }

    public func pause() {
        guard playbackState == .playing else { return }
        player.pause()
        playbackState = .paused
        publishNowPlaying()
    }

    public func togglePlayPause() {
        switch playbackState.toggled() {
        case .paused:
            pause()
        case .playing:
            play()
        case .idle, .failed:
            break
        }
    }

    public func seek(to time: TimeInterval) {
        guard time.isFinite,
              queue.currentEntry != nil,
              playbackState == .playing || playbackState == .paused else {
            return
        }
        let maximum = duration
        let clamped = maximum > 0 ? min(max(0, time), maximum) : max(0, time)
        player.seek(to: CMTime(seconds: clamped, preferredTimescale: 600))
        publishNowPlaying(position: clamped)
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
        durationTask?.cancel()
        durationTask = nil
        trackDuration = 0

        let client = self.client
        let trackID = entry.track.id
        let task = Task { try await client.resolveStream(for: trackID) }
        resolveTask = task
        status = "Resolviendo audio…"

        do {
            let stream = try await task.value
            guard generation == playGeneration, queue.currentEntry?.id == entry.id else { return }
            resolveTask = nil
            let asset = AVURLAsset(url: stream.url)
            let item = AVPlayerItem(asset: asset)
            let resolvedDuration = stream.duration
            if let resolvedDuration {
                item.forwardPlaybackEndTime = CMTime(seconds: resolvedDuration, preferredTimescale: 44100)
            }
            let knownDuration = resolvedDuration ?? Self.seconds(from: item.duration) ?? 0
            trackDuration = knownDuration
            player.replaceCurrentItem(with: item)
            player.play()
            playbackState = .playing
            status = "Reproduciendo"
            observeEnd(of: item)
            publishNowPlaying(position: 0, duration: knownDuration)
            if resolvedDuration == nil {
                loadDuration(of: asset, for: entry.id)
            }
            requestRadioIfNeeded()
        } catch {
            guard generation == playGeneration else { return }
            if Task.isCancelled || (error as? URLError)?.code == .cancelled {
                return
            }
            resolveTask = nil
            playbackState = .failed
            publishNowPlaying()
            status = "Error al resolver: \(error.localizedDescription)"
        }
    }

    private func loadDuration(of asset: AVURLAsset, for entryID: UUID) {
        durationTask?.cancel()
        durationTask = Task { [weak self] in
            guard let time = try? await asset.load(.duration),
                  let seconds = Self.seconds(from: time) else {
                return
            }
            guard !Task.isCancelled,
                  let self,
                  self.queue.currentEntry?.id == entryID,
                  self.trackDuration <= 0,
                  self.playbackState == .playing || self.playbackState == .paused else {
                return
            }
            self.trackDuration = seconds
            self.nowPlayingController?.updateDuration(seconds)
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
        durationTask?.cancel()
        durationTask = nil
        invalidateRadioRequest()
        player.pause()
        trackDuration = 0
        playbackState = .idle
        publishNowPlaying()
        status = "Fin de la cola"
    }

    private func restartCurrentTrack() {
        guard queue.currentEntry != nil, player.currentItem != nil else { return }
        player.seek(to: .zero)
        player.play()
        playbackState = .playing
        status = "Reproduciendo"
        publishNowPlaying(position: 0)
    }

    private func publishNowPlaying(
        position: TimeInterval? = nil,
        duration: TimeInterval? = nil
    ) {
        nowPlayingController?.update(
            state: playbackState,
            position: position,
            duration: duration
        )
    }

    private static func seconds(from time: CMTime) -> TimeInterval? {
        guard time.isValid else { return nil }
        let seconds = time.seconds
        return seconds.isFinite && seconds >= 0 ? seconds : nil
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
