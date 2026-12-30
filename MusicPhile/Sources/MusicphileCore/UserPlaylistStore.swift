import Combine
import Foundation
import os

/// Pista guardada dentro de una playlist creada por el usuario.
public struct UserPlaylistTrack: Codable, Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let artist: String
    public let thumbnailURL: URL?

    public init(id: String, title: String, artist: String, thumbnailURL: URL?) {
        self.id = id
        self.title = title
        self.artist = artist
        self.thumbnailURL = thumbnailURL
    }

    public init(track: Track) {
        self.id = track.id
        self.title = track.title
        self.artist = track.artist
        self.thumbnailURL = track.thumbnailURL
    }

    public var track: Track {
        Track(id: id, title: title, artist: artist, thumbnailURL: thumbnailURL)
    }
}

/// Playlist local creada por el usuario.
public struct UserPlaylist: Codable, Identifiable, Hashable, Sendable {
    public let id: UUID
    public var name: String
    public let createdAt: Date
    public var tracks: [UserPlaylistTrack]

    public init(
        id: UUID = UUID(),
        name: String,
        createdAt: Date = Date(),
        tracks: [UserPlaylistTrack] = []
    ) {
        self.id = id
        self.name = name
        self.createdAt = createdAt
        self.tracks = tracks
    }

    public var coverURL: URL? {
        tracks.first?.thumbnailURL
    }
}

/// Almacén local de playlists creadas por el usuario.
@MainActor
public final class UserPlaylistStore: ObservableObject {
    private static let debounceNanoseconds: UInt64 = 5_000_000_000
    private static let logger = Logger(subsystem: "com.musicphile", category: "playlists")

    @Published public private(set) var playlists: [UserPlaylist] = []

    private let fileURL: URL
    private var saveTask: Task<Void, Never>?

    public init(fileURL: URL? = nil) {
        self.fileURL = fileURL ?? Self.defaultFileURL()
        loadFromDisk()
    }

    @discardableResult
    public func createPlaylist(name: String) -> UserPlaylist? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let playlist = UserPlaylist(name: trimmed)
        playlists.insert(playlist, at: 0)
        scheduleSave()
        return playlist
    }

    public func addTrack(_ track: Track, to playlistID: UUID) {
        guard let index = playlists.firstIndex(where: { $0.id == playlistID }) else { return }
        guard !playlists[index].tracks.contains(where: { $0.id == track.id }) else { return }
        playlists[index].tracks.append(UserPlaylistTrack(track: track))
        scheduleSave()
    }

    public func removeTrack(_ trackID: String, from playlistID: UUID) {
        guard let index = playlists.firstIndex(where: { $0.id == playlistID }) else { return }
        let before = playlists[index].tracks.count
        playlists[index].tracks.removeAll { $0.id == trackID }
        if playlists[index].tracks.count != before {
            scheduleSave()
        }
    }

    // MARK: - Persistencia

    private static func defaultFileURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory())
                .appendingPathComponent("Library", isDirectory: true)
                .appendingPathComponent("Application Support", isDirectory: true)
        return base
            .appendingPathComponent("Musicphile", isDirectory: true)
            .appendingPathComponent("playlists.json")
    }

    private func loadFromDisk() {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        do {
            let data = try Data(contentsOf: fileURL)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            playlists = try decoder.decode([UserPlaylist].self, from: data)
        } catch {
            playlists = []
            Self.logger.error(
                "No se pudieron cargar las playlists: \(error.localizedDescription, privacy: .public)"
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
            let data = try encoder.encode(playlists)
            try data.write(to: fileURL, options: [.atomic])
        } catch {
            Self.logger.error(
                "No se pudieron guardar las playlists: \(error.localizedDescription, privacy: .public)"
            )
        }
    }
}
