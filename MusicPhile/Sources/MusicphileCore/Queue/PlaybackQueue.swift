import Foundation

public enum QueueRepeatMode: String, Sendable, Equatable, Hashable, CaseIterable, Codable {
    case off
    case all
    case one
}

public typealias RepeatMode = QueueRepeatMode

/// Cola de reproducción con una única fuente de verdad para las entradas.
///
/// El orden de las secciones siempre es `context`, `user` y `autoplay`.
/// `user` nunca se mezcla con el shuffle.
public struct PlaybackQueue: Sendable, Equatable {
    public typealias Section = QueueSection
    public typealias RepeatMode = QueueRepeatMode

    public var entries: [QueueEntry]
    public var currentIndex: Int?
    public var isShuffled: Bool {
        didSet {
            guard isShuffled != oldValue else { return }
            applyShuffleState()
        }
    }
    public var repeatMode: QueueRepeatMode

    public init(
        entries: [QueueEntry] = [],
        currentIndex: Int? = nil,
        isShuffled: Bool = false,
        repeatMode: QueueRepeatMode = .off
    ) {
        self.entries = entries
        self.currentIndex = currentIndex
        self.isShuffled = isShuffled
        self.repeatMode = repeatMode
    }

    public var currentEntry: QueueEntry? {
        guard let currentIndex, entries.indices.contains(currentIndex) else { return nil }
        return entries[currentIndex]
    }

    public var currentTrack: Track? {
        currentEntry?.track
    }

    public var entriesAfterCurrentCount: Int {
        guard let currentIndex, entries.indices.contains(currentIndex) else { return 0 }
        return max(0, entries.count - currentIndex - 1)
    }

    // MARK: - Contexto y sección de usuario

    /// Sustituye el contexto actual conservando la sección `user`.
    /// Las pistas anteriores a `index` se mantienen para poder volver atrás.
    public mutating func startContext(_ tracks: [Track], startingAt index: Int = 0) {
        let user = entries.filter { $0.section == .user }
        let context = tracks.enumerated().map { offset, track in
            QueueEntry(track: track, section: .context, originalIndex: offset)
        }

        guard !context.isEmpty else {
            entries = user
            currentIndex = nil
            return
        }

        let clampedIndex = min(max(index, 0), context.count - 1)
        let selectedID = context[clampedIndex].id

        entries = context + user
        restoreCurrent(id: selectedID)

        if isShuffled {
            let shuffledContext = shuffledDistinct(entries.filter { $0.section == .context })
            let preservedUser = entries.filter { $0.section == .user }
            entries = shuffledContext + preservedUser
            restoreCurrent(id: selectedID)
        }
    }

    public mutating func startContext(tracks: [Track], startingAt index: Int = 0) {
        startContext(tracks, startingAt: index)
    }

    public mutating func replaceContext(with tracks: [Track], startingAt index: Int = 0) {
        startContext(tracks, startingAt: index)
    }

    /// "Reproducir a continuación": inserta al inicio de la sección `user`.
    @discardableResult
    public mutating func playNext(_ track: Track) -> QueueEntry {
        let currentID = currentEntry?.id
        var user = entries.filter { $0.section == .user }
        let newEntry = QueueEntry(track: track, section: .user, originalIndex: 0)
        user.insert(newEntry, at: 0)

        entries = entries.filter { $0.section == .context } + user + entries.filter { $0.section == .autoplay }
        reindexUser()
        restoreCurrent(id: currentID)

        return entries.first { $0.id == newEntry.id } ?? newEntry
    }

    /// "Añadir a la cola": inserta al final de la sección `user`.
    @discardableResult
    public mutating func addToQueue(_ track: Track) -> QueueEntry {
        let currentID = currentEntry?.id
        var user = entries.filter { $0.section == .user }
        let newEntry = QueueEntry(track: track, section: .user, originalIndex: user.count)
        user.append(newEntry)

        entries = entries.filter { $0.section == .context } + user + entries.filter { $0.section == .autoplay }
        reindexUser()
        restoreCurrent(id: currentID)

        return entries.first { $0.id == newEntry.id } ?? newEntry
    }

    /// Añade pistas a la sección `autoplay` respetando su orden original.
    public mutating func addToAutoplay(_ tracks: [Track]) {
        guard !tracks.isEmpty else { return }

        let currentID = currentEntry?.id
        let existingAutoplay = entries.filter { $0.section == .autoplay }
        let nextOriginalIndex = (existingAutoplay.map(\.originalIndex).max() ?? -1) + 1
        let newEntries = tracks.enumerated().map { offset, track in
            QueueEntry(
                track: track,
                section: .autoplay,
                originalIndex: nextOriginalIndex + offset
            )
        }

        let autoplay = existingAutoplay + newEntries
        entries = entries.filter { $0.section == .context }
            + entries.filter { $0.section == .user }
            + (isShuffled ? shuffledDistinct(autoplay) : autoplay)
        restoreCurrent(id: currentID)
    }

    public mutating func appendAutoplay(_ tracks: [Track]) {
        addToAutoplay(tracks)
    }

    public mutating func appendToAutoplay(_ tracks: [Track]) {
        addToAutoplay(tracks)
    }

    // MARK: - Selección

    /// Salta a una entrada. Si es de `autoplay`, se convierte en el nuevo contexto
    /// y se descartan las demás entradas de `autoplay`, conservando `user`.
    @discardableResult
    public mutating func selectEntry(at index: Int) -> QueueEntry? {
        guard entries.indices.contains(index) else { return nil }

        if entries[index].section == .autoplay {
            let selected = entries[index]
            let promoted = QueueEntry(
                id: selected.id,
                track: selected.track,
                section: .context,
                originalIndex: 0
            )
            let user = entries.filter { $0.section == .user }
            entries = [promoted] + user
            currentIndex = 0
            return promoted
        }

        currentIndex = index
        return entries[index]
    }

    @discardableResult
    public mutating func selectEntry(id: UUID) -> QueueEntry? {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return nil }
        return selectEntry(at: index)
    }

    @discardableResult
    public mutating func jump(to index: Int) -> QueueEntry? {
        selectEntry(at: index)
    }

    // MARK: - Shuffle y repetición

    public mutating func toggleShuffle() {
        isShuffled.toggle()
    }

    public mutating func setShuffle(_ enabled: Bool) {
        guard isShuffled != enabled else { return }
        isShuffled = enabled
    }

    public mutating func cycleRepeatMode() {
        switch repeatMode {
        case .off: repeatMode = .all
        case .all: repeatMode = .one
        case .one: repeatMode = .off
        }
    }

    public mutating func setRepeatMode(_ mode: QueueRepeatMode) {
        repeatMode = mode
    }

    // MARK: - Avance

    /// Devuelve la nueva entrada actual o `nil` si la cola terminó con `.off`.
    @discardableResult
    public mutating func next() -> QueueEntry? {
        guard !entries.isEmpty else { return nil }

        guard let currentIndex, entries.indices.contains(currentIndex) else {
            self.currentIndex = 0
            return entries[0]
        }

        if repeatMode == .one {
            return entries[currentIndex]
        }

        let nextIndex = currentIndex + 1
        if entries.indices.contains(nextIndex) {
            self.currentIndex = nextIndex
            return entries[nextIndex]
        }

        if repeatMode == .all {
            self.currentIndex = 0
            return entries[0]
        }

        return nil
    }

    /// Devuelve la entrada anterior o `nil` si no hay anterior disponible.
    @discardableResult
    public mutating func previous() -> QueueEntry? {
        guard !entries.isEmpty else { return nil }

        guard let currentIndex, entries.indices.contains(currentIndex) else {
            self.currentIndex = 0
            return entries[0]
        }

        if currentIndex > 0 {
            self.currentIndex = currentIndex - 1
            return entries[currentIndex - 1]
        }

        if repeatMode == .all {
            self.currentIndex = entries.count - 1
            return entries[entries.count - 1]
        }

        return nil
    }

    // MARK: - Internos

    private mutating func applyShuffleState() {
        let currentID = currentEntry?.id
        let context = entries.filter { $0.section == .context }
        let user = entries.filter { $0.section == .user }
        let autoplay = entries.filter { $0.section == .autoplay }

        if isShuffled {
            entries = shuffledDistinct(context) + user + shuffledDistinct(autoplay)
        } else {
            entries = restoredOrder(context) + user + restoredOrder(autoplay)
        }
        restoreCurrent(id: currentID)
    }

    private func shuffledDistinct(_ entries: [QueueEntry]) -> [QueueEntry] {
        guard entries.count > 1 else { return entries }
        var result = entries
        let originalOrder = result.map(\.id)
        result.shuffle()
        if result.map(\.id) == originalOrder {
            result.swapAt(0, 1)
        }
        return result
    }

    private func restoredOrder(_ entries: [QueueEntry]) -> [QueueEntry] {
        entries.enumerated()
            .sorted { lhs, rhs in
                if lhs.element.originalIndex != rhs.element.originalIndex {
                    return lhs.element.originalIndex < rhs.element.originalIndex
                }
                return lhs.offset < rhs.offset
            }
            .map(\.element)
    }

    private mutating func restoreCurrent(id: UUID?) {
        guard let id, let index = entries.firstIndex(where: { $0.id == id }) else {
            currentIndex = nil
            return
        }
        currentIndex = index
    }

    private mutating func reindexUser() {
        var index = 0
        for position in entries.indices where entries[position].section == .user {
            entries[position].originalIndex = index
            index += 1
        }
    }
}
