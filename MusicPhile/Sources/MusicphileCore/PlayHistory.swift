import Foundation
import Observation
import os

/// Entrada del historial de reproducción.
public struct PlayHistoryEntry: Codable, Identifiable, Hashable, Sendable {
    public let id: UUID
    public let trackID: String
    public let title: String
    public let artist: String
    public let thumbnailURL: URL?
    public let albumTitle: String?
    public let playedAt: Date

    public init(
        id: UUID = UUID(),
        trackID: String,
        title: String,
        artist: String,
        thumbnailURL: URL?,
        albumTitle: String? = nil,
        playedAt: Date = Date()
    ) {
        self.id = id
        self.trackID = trackID
        self.title = title
        self.artist = artist
        self.thumbnailURL = thumbnailURL
        self.albumTitle = albumTitle
        self.playedAt = playedAt
    }

    public var track: Track {
        Track(
            id: trackID,
            title: title,
            artist: artist,
            thumbnailURL: thumbnailURL
        )
    }
}

/// Historial local de canciones reproducidas. Observa el inicio real de
/// reproducción de `PlaybackService` sin modificarlo.
@MainActor
@Observable
public final class PlayHistory {
    public static let limit = 500
    private static let debounceNanoseconds: UInt64 = 5_000_000_000
    private static let logger = Logger(subsystem: "com.musicphile", category: "history")

    public private(set) var entries: [PlayHistoryEntry] = []

    private let fileURL: URL
    private var saveTask: Task<Void, Never>?

    public init(playback: PlaybackService? = nil, fileURL: URL? = nil) {
        self.fileURL = fileURL ?? Self.defaultFileURL()
        loadFromDisk()
        if let playback {
            observePlayback(playback)
        }
    }

    /// Registra una entrada al empezar a sonar una pista.
    public func record(
        track: Track,
        albumTitle: String? = nil,
        at date: Date = Date()
    ) {
        let entry = PlayHistoryEntry(
            trackID: track.id,
            title: track.title,
            artist: track.artist,
            thumbnailURL: track.thumbnailURL,
            albumTitle: albumTitle,
            playedAt: date
        )
        entries.insert(entry, at: 0)
        if entries.count > Self.limit {
            entries.removeLast(entries.count - Self.limit)
        }
        scheduleSave()
    }

    // MARK: - Observación de inicio de reproducción

    private func observePlayback(_ playback: PlaybackService) {
        withObservationTracking {
            _ = playback.status
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.observePlayback(playback)
                self.recordIfPlaybackStarted(playback)
            }
        }
    }

    private func recordIfPlaybackStarted(_ playback: PlaybackService) {
        guard playback.status == "Reproduciendo",
              playback.playbackState == .playing,
              let track = playback.nowPlaying else {
            return
        }
        record(track: track)
    }

    // MARK: - Persistencia

    private static func defaultFileURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory())
                .appendingPathComponent("Library", isDirectory: true)
                .appendingPathComponent("Application Support", isDirectory: true)
        return base
            .appendingPathComponent("Musicphile", isDirectory: true)
            .appendingPathComponent("history.json")
    }

    private func loadFromDisk() {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        do {
            let data = try Data(contentsOf: fileURL)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let decoded = try decoder.decode([PlayHistoryEntry].self, from: data)
            entries = Array(
                decoded
                    .sorted { $0.playedAt > $1.playedAt }
                    .prefix(Self.limit)
            )
        } catch {
            entries = []
            Self.logger.error(
                "No se pudo cargar el historial: \(error.localizedDescription, privacy: .public)"
            )
        }
    }

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            do {
                try await Task.sleep(nanoseconds: Self.debounceNanoseconds)
            } catch {
                return
            }
            guard let self, !Task.isCancelled else { return }
            self.saveTask = nil
            self.writeToDisk()
        }
    }

    private func writeToDisk() {
        do {
            let directory = fileURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(
                at: directory,
                withIntermediateDirectories: true
            )
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(entries)
            try data.write(to: fileURL, options: [.atomic])
        } catch {
            Self.logger.error(
                "No se pudo guardar el historial: \(error.localizedDescription, privacy: .public)"
            )
        }
    }
}
