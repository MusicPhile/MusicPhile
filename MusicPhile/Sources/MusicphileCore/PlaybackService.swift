import AVFoundation
import Combine

/// Servicio de reproducción. Es el único que toca `AVPlayer`.
/// Coordina la cola, la resolución de streams, la precarga de radio y el Now Playing.
@MainActor
public final class PlaybackService: ObservableObject {

    /// NUEVO: evento publicado una vez por pista que empieza a sonar.
    /// El historial lo usa en lugar de leer el texto de `status`, que se repite
    /// al reiniciar una pista y provocaba entradas duplicadas.
    public struct TrackStart: Equatable, Sendable {
        public let id: UUID
        public let track: Track
    }

    @Published public private(set) var queue: PlaybackQueue
    @Published public private(set) var playbackState: PlaybackState = .idle
    @Published public private(set) var status = "Listo"
    @Published public private(set) var playbackError: MusicphileError?

    /// NUEVO: último inicio de pista. `nil` hasta que suena la primera.
    @Published public private(set) var trackStart: TrackStart?

    /// Última posición publicada por el observador periódico de `AVPlayer`.
    @Published public private(set) var currentTime: TimeInterval = 0

    public var nowPlayingController: NowPlayingController? {
        didSet { publishNowPlaying() }
    }

    public var isPlaying: Bool {
        playbackState == .playing
    }

    public var nowPlaying: Track? {
        queue.currentEntry?.track
    }

    /// Duración conocida de la pista: primero la de `/player`, después la del asset.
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

    // Tareas y observadores. Cada uno se cancela al cambiar de pista.
    private var endTask: Task<Void, Never>?
    private var failureTask: Task<Void, Never>?
    private var statusObservation: NSKeyValueObservation?
    private var timeObserver: Any?
    private var resolveTask: Task<ResolvedAudioStream, any Error>?
    private var radioTask: Task<Void, Never>?
    private var durationTask: Task<Void, Never>?

    // Contadores de generación: descartan respuestas tardías de una pista anterior.
    private var playGeneration = 0
    private var radioGeneration = 0
    private var radioSourceEntryID: UUID?

    /// Duración de la pista actual en segundos. Viene de `/player` (ver `ResolvedAudioStream`).
    private var trackDuration: TimeInterval = 0

    public init(client: InnerTubeClient, queue: PlaybackQueue = PlaybackQueue()) {
        self.client = client
        self.queue = queue
    }

    // MARK: - Comandos de reproducción

    /// Reproduce una pista sola, sin contexto.
    public func play(_ track: Track) async {
        await play([track], startingAt: 0)
    }

    /// Reproduce una pista dentro de una lista de contexto (álbum, playlist, resultados).
    public func play(_ track: Track, in context: [Track]) async {
        let tracks = context.isEmpty ? [track] : context
        let index = tracks.firstIndex(where: { $0.id == track.id }) ?? 0
        await play(tracks, startingAt: index)
    }

    /// Reemplaza el contexto de la cola y empieza en `index`.
    public func play(_ tracks: [Track], startingAt index: Int) async {
        guard !tracks.isEmpty else { return }
        queue.startContext(tracks, startingAt: index)
        invalidateRadioRequest()
        await playCurrentEntry()
    }

    /// Reproduce una entrada concreta de la cola.
    public func playEntry(_ entry: QueueEntry) async {
        await playEntry(id: entry.id)
    }

    /// Reproduce la entrada de la cola con ese identificador.
    /// Si es de autoplay, la radio anterior deja de ser válida.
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

    /// Reanuda la reproducción, o inicia la pista actual si estaba detenida.
    public func play() {
        switch playbackState {
        case .playing:
            return
        case .paused:
            player.play()
            playbackState = .playing
            startTimeObserverIfNeeded()
            publishNowPlaying()
        case .idle, .failed:
            guard queue.currentEntry != nil else { return }
            Task { [weak self] in
                await self?.playCurrentEntry()
            }
        }
    }

    /// Pausa y guarda la posición actual para poder reanudar.
    public func pause() {
        guard playbackState == .playing else { return }
        player.pause()
        stopTimeObserver()
        let seconds = player.currentTime().seconds
        if seconds.isFinite && seconds >= 0 {
            currentTime = seconds
        }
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

    /// Volumen propio de la app (0 a 1). No cambia el volumen del sistema.
    public func setVolume(_ volume: Double) {
        let clamped = min(max(volume, 0), 1)
        player.volume = Float(clamped)
    }

    /// Mueve la reproducción a una posición exacta, sin tolerancia.
    /// Solo actúa si hay pista y está sonando o en pausa.
    public func seek(to seconds: Double) {
        guard seconds.isFinite,
              queue.currentEntry != nil,
              playbackState == .playing || playbackState == .paused else {
            return
        }
        let maximum = duration
        let clamped = maximum > 0 ? min(max(0, seconds), maximum) : max(0, seconds)
        player.seek(
            to: CMTime(seconds: clamped, preferredTimescale: 600),
            toleranceBefore: .zero,
            toleranceAfter: .zero
        )
        currentTime = clamped
        publishNowPlaying(position: clamped)
    }

    public func toggleShuffle() {
        queue.toggleShuffle()
    }

    public func cycleRepeatMode() {
        queue.cycleRepeatMode()
    }

    /// Pasa a la siguiente pista de la cola. Si no hay, detiene la reproducción.
    public func next() async {
        guard queue.next() != nil else {
            stopAtEndOfQueue()
            return
        }
        await playCurrentEntry()
    }

    /// Si la pista lleva más de 3 segundos, la reinicia; si no, va a la anterior.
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

    // MARK: - Regla de «anterior» (pura, probable en pruebas)

    nonisolated static func previousAction(currentTime: TimeInterval) -> PreviousAction {
        currentTime <= 3 ? .previousTrack : .restartCurrent
    }

    enum PreviousAction: Equatable {
        case previousTrack
        case restartCurrent
    }

    // MARK: - Reproducción de la entrada actual

    /// Resuelve el stream de la pista actual y la pone a sonar.
    /// Cancela cualquier resolución anterior y descarta su resultado si llega tarde.
    private func playCurrentEntry() async {
        guard let entry = queue.currentEntry else {
            resolveTask?.cancel()
            resolveTask = nil
            invalidateRadioRequest()
            stopAtEndOfQueue()
            status = "Cola vacía"
            return
        }

        // Si la radio se pidió para otra entrada, ya no sirve.
        if let radioSourceEntryID, radioSourceEntryID != entry.id {
            invalidateRadioRequest()
        }

        // Nueva generación: cualquier respuesta de la generación anterior se ignora.
        playGeneration += 1
        let generation = playGeneration

        // Limpia el estado de la pista anterior.
        resolveTask?.cancel()
        endTask?.cancel()
        endTask = nil
        durationTask?.cancel()
        durationTask = nil
        failureTask?.cancel()
        failureTask = nil
        statusObservation?.invalidate()
        statusObservation = nil
        stopTimeObserver()
        trackDuration = 0
        currentTime = 0
        playbackError = nil

        let client = self.client
        let trackID = entry.track.id
        let task = Task { try await client.resolveStream(for: trackID) }
        resolveTask = task
        status = "Cargando…"

        do {
            let stream = try await task.value
            // Si mientras esperábamos cambió la pista, esta respuesta ya no aplica.
            guard generation == playGeneration, queue.currentEntry?.id == entry.id else { return }
            resolveTask = nil

            let asset = AVURLAsset(url: stream.url)
            let item = AVPlayerItem(asset: asset)

            // La duración de /player es la correcta. Se fija el fin para que
            // AVPlayer no siga en silencio hasta la duración inflada del archivo.
            let resolvedDuration = stream.duration
            if let resolvedDuration {
                item.forwardPlaybackEndTime = CMTime(seconds: resolvedDuration, preferredTimescale: 44100)
            }
            let knownDuration = resolvedDuration ?? Self.seconds(from: item.duration) ?? 0
            trackDuration = knownDuration

            player.replaceCurrentItem(with: item)
            player.play()
            playbackState = .playing
            startTimeObserverIfNeeded()
            playbackError = nil
            status = "Reproduciendo"

            // NUEVO: evento de inicio real, una vez por pista que empieza a sonar.
            trackStart = TrackStart(id: UUID(), track: entry.track)

            observeEnd(of: item)
            publishNowPlaying(position: 0, duration: knownDuration)

            // Notificación de la canción. Si no hay permiso o portada, no bloquea nada.
            let artwork: CGImage? = await artworkForNotification(track: entry.track)
            await TrackNotifier.shared.notify(track: entry.track, artwork: artwork)

            // Sin duración de /player, se pide al asset en segundo plano.
            if resolvedDuration == nil {
                loadDuration(of: asset, for: entry.id)
            }

            // Si quedan pocas pistas, pide la radio para rellenar el autoplay.
            requestRadioIfNeeded()
        } catch {
            guard generation == playGeneration else { return }
            if Task.isCancelled || error is CancellationError || (error as? URLError)?.code == .cancelled {
                return
            }
            resolveTask = nil

            let mapped: MusicphileError
            if let musicphileError = error as? MusicphileError {
                mapped = musicphileError
            } else {
                mapped = MusicphileError(from: error)
            }
            playbackError = mapped
            playbackState = .failed
            publishNowPlaying()
            status = "Error: \(mapped.userMessage)"
        }
    }

    /// Pide la duración al asset sin bloquear la reproducción.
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

    /// Portada para la notificación: primero memoria, después disco. Nunca descarga red.
    private func artworkForNotification(track: Track) async -> CGImage? {
        guard let url = track.thumbnailURL else { return nil }
        if let image = await ImageCache.shared.memoryImage(for: url, maxPixel: 600) {
            return image
        }
        guard let data = await ImageCache.shared.diskData(for: url) else { return nil }
        return ImageCache.decode(data: data, maxPixel: 600)
    }

    // MARK: - Fin de pista y fallos

    /// Escucha el fin de la pista y los fallos de reproducción de este item.
    private func observeEnd(of item: AVPlayerItem) {
        endTask?.cancel()
        failureTask?.cancel()
        statusObservation?.invalidate()
        statusObservation = nil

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

        failureTask = Task { [weak self] in
            let notifications = NotificationCenter.default.notifications(
                named: AVPlayerItem.failedToPlayToEndTimeNotification,
                object: item
            )
            for await notification in notifications {
                guard !Task.isCancelled else { return }
                let error = notification.userInfo?[AVPlayerItemFailedToPlayToEndTimeErrorKey] as? Error
                await self?.handlePlaybackFailure(error, for: item)
                return
            }
        }

        statusObservation = item.observe(\.status, options: [.new]) { [weak self] item, change in
            guard change.newValue == .failed else { return }
            let error = item.error
            Task { @MainActor [weak self] in
                self?.handlePlaybackFailure(error, for: item)
            }
        }
    }

    /// Mapea un fallo de AVPlayer a `MusicphileError` y publica el estado de error.
    private func handlePlaybackFailure(_ error: Error?, for item: AVPlayerItem) {
        guard player.currentItem === item, playbackError == nil else { return }
        stopTimeObserver()

        let mapped: MusicphileError
        if let error {
            mapped = MusicphileError(from: error)
        } else {
            mapped = MusicphileError.playbackFailed.logged(
                originalCode: "AVPlayerItem.failed",
                context: "playback"
            )
        }

        playbackError = mapped
        playbackState = .failed
        status = "Error: \(mapped.userMessage)"
        publishNowPlaying()
    }

    /// Avanza a la siguiente pista al terminar la actual.
    private func trackDidEnd(for item: AVPlayerItem) async {
        guard player.currentItem === item else { return }
        guard queue.next() != nil else {
            stopAtEndOfQueue()
            return
        }
        await playCurrentEntry()
    }

    /// Detiene todo al llegar al final de la cola y limpia el estado.
    private func stopAtEndOfQueue() {
        playGeneration += 1
        resolveTask?.cancel()
        resolveTask = nil
        endTask?.cancel()
        endTask = nil
        failureTask?.cancel()
        failureTask = nil
        statusObservation?.invalidate()
        statusObservation = nil
        stopTimeObserver()
        durationTask?.cancel()
        durationTask = nil
        invalidateRadioRequest()
        player.pause()
        trackDuration = 0
        currentTime = 0
        playbackError = nil
        playbackState = .idle
        publishNowPlaying()
        status = "Fin de la cola"
    }

    /// Vuelve al inicio de la pista actual sin cambiar de pista.
    private func restartCurrentTrack() {
        guard queue.currentEntry != nil, player.currentItem != nil else { return }
        player.seek(to: .zero)
        player.play()
        playbackState = .playing
        startTimeObserverIfNeeded()
        currentTime = 0
        status = "Reproduciendo"
        publishNowPlaying(position: 0)
    }

    // MARK: - Progreso

    /// Observador periódico de 1 Hz. Se crea una vez y se cancela al pausar.
    private func startTimeObserverIfNeeded() {
        guard timeObserver == nil else { return }
        let interval = CMTime(seconds: 1, preferredTimescale: 600)
        timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.currentTime = Self.seconds(from: time) ?? 0
            }
        }
    }

    private func stopTimeObserver() {
        guard let timeObserver else { return }
        player.removeTimeObserver(timeObserver)
        self.timeObserver = nil
    }

    /// Envía el estado al Now Playing del sistema.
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

    // MARK: - Radio (autoplay)

    /// Pide la radio de la pista actual si quedan menos de 2 pistas después de ella.
    /// Solo hay una petición activa a la vez.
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
                // Un fallo de radio no detiene la reproducción; simplemente no hay autoplay.
                self?.finishRadio(
                    nil,
                    generation: generation,
                    sourceEntryID: sourceEntryID,
                    sourceVideoID: sourceVideoID
                )
            }
        }
    }

    /// Añade las pistas de radio al autoplay, si la petición sigue siendo válida.
    private func finishRadio(
        _ tracks: [Track]?,
        generation: Int,
        sourceEntryID: UUID,
        sourceVideoID: String
    ) {
        guard generation == radioGeneration, radioSourceEntryID == sourceEntryID else { return }
        radioTask = nil
        guard let tracks, !tracks.isEmpty else { return }

        // Excluye la pista de origen para no repetirla.
        let filtered = tracks.filter { $0.id != sourceVideoID }
        guard !filtered.isEmpty else { return }
        queue.addToAutoplay(filtered)
    }

    /// Descarta la radio pendiente y marca como obsoletas las respuestas en vuelo.
    private func invalidateRadioRequest() {
        radioGeneration += 1
        radioTask?.cancel()
        radioTask = nil
        radioSourceEntryID = nil
    }
}
