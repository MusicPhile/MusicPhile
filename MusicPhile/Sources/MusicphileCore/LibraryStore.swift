import Combine
import Foundation
import os

/// Canción marcada con «Me gusta» en la biblioteca local.
public struct LikedSong: Codable, Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let artist: String
    public let thumbnailURL: URL?
    public let albumTitle: String?

    public init(
        id: String,
        title: String,
        artist: String,
        thumbnailURL: URL?,
        albumTitle: String? = nil
    ) {
        self.id = id
        self.title = title
        self.artist = artist
        self.thumbnailURL = thumbnailURL
        self.albumTitle = albumTitle
    }

    public var track: Track {
        Track(id: id, title: title, artist: artist, thumbnailURL: thumbnailURL)
    }
}

/// Álbum guardado en la biblioteca local.
public struct SavedAlbum: Codable, Identifiable, Hashable, Sendable {
    public let id: String
    public let browseId: String?
    public let title: String
    public let artist: String
    public let thumbnailURL: URL?

    public init(
        id: String,
        browseId: String?,
        title: String,
        artist: String,
        thumbnailURL: URL?
    ) {
        self.id = id
        self.browseId = browseId
        self.title = title
        self.artist = artist
        self.thumbnailURL = thumbnailURL
    }
}

/// Artista seguido en la biblioteca local.
public struct SavedArtist: Codable, Identifiable, Hashable, Sendable {
    public let id: String
    public let browseId: String?
    public let name: String
    public let thumbnailURL: URL?

    public init(
        id: String,
        browseId: String?,
        name: String,
        thumbnailURL: URL?
    ) {
        self.id = id
        self.browseId = browseId
        self.name = name
        self.thumbnailURL = thumbnailURL
    }
}

// TODO: sincronizar con la cuenta de Google al implementar login
/// Almacén local de canciones con «Me gusta», álbumes guardados y artistas
/// seguidos. Las listas empiezan vacías y se persisten con debounce.
@MainActor
public final class LibraryStore: ObservableObject {
    private static let debounceNanoseconds: UInt64 = 5_000_000_000
    private static let logger = Logger(subsystem: "com.musicphile", category: "library")

    @Published public private(set) var likedSongs: [LikedSong] = []
    @Published public private(set) var savedAlbums: [SavedAlbum] = []
    @Published public private(set) var followedArtists: [SavedArtist] = []

    private let fileURL: URL
    private var saveTask: Task<Void, Never>?

    private struct StoredLibrary: Codable {
        var likedSongs: [LikedSong]
        var savedAlbums: [SavedAlbum]
        var followedArtists: [SavedArtist]

        enum CodingKeys: String, CodingKey {
            case likedSongs
            case savedAlbums
            case followedArtists
        }

        init(
            likedSongs: [LikedSong] = [],
            savedAlbums: [SavedAlbum] = [],
            followedArtists: [SavedArtist] = []
        ) {
            self.likedSongs = likedSongs
            self.savedAlbums = savedAlbums
            self.followedArtists = followedArtists
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            likedSongs = try container.decodeIfPresent([LikedSong].self, forKey: .likedSongs) ?? []
            savedAlbums = try container.decodeIfPresent([SavedAlbum].self, forKey: .savedAlbums) ?? []
            followedArtists = try container.decodeIfPresent([SavedArtist].self, forKey: .followedArtists) ?? []
        }
    }

    public init(fileURL: URL? = nil) {
        self.fileURL = fileURL ?? Self.defaultFileURL()
        loadFromDisk()
    }

    // MARK: - Canciones

    public func isLiked(trackID: String) -> Bool {
        likedSongs.contains { $0.id == trackID }
    }

    public func toggleLike(_ track: Track, albumTitle: String? = nil) {
        if let index = likedSongs.firstIndex(where: { $0.id == track.id }) {
            likedSongs.remove(at: index)
        } else {
            likedSongs.insert(
                LikedSong(
                    id: track.id,
                    title: track.title,
                    artist: track.artist,
                    thumbnailURL: track.thumbnailURL,
                    albumTitle: albumTitle
                ),
                at: 0
            )
        }
        scheduleSave()
    }

    // MARK: - Álbumes

    public func isAlbumSaved(browseId: String) -> Bool {
        let trimmed = browseId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        return savedAlbums.contains { $0.id == trimmed || $0.browseId == trimmed }
    }

    public func toggleAlbum(_ album: Album) {
        let trimmedId = album.id.trimmingCharacters(in: .whitespacesAndNewlines)
        let browseId = trimmedId.isEmpty ? nil : trimmedId
        let fallbackId = "album-\(Self.normalized(album.title))"
        let targetId = browseId ?? fallbackId

        if let index = savedAlbums.firstIndex(where: { saved in
            saved.id == targetId
                || (browseId != nil && saved.browseId == browseId)
                || (saved.title == album.title && saved.artist == album.artist)
        }) {
            savedAlbums.remove(at: index)
        } else {
            savedAlbums.insert(
                SavedAlbum(
                    id: targetId,
                    browseId: browseId,
                    title: album.title,
                    artist: album.artist,
                    thumbnailURL: album.thumbnailURL
                ),
                at: 0
            )
        }
        scheduleSave()
    }

    // MARK: - Artistas

    public func isArtistFollowed(name: String, browseId: String?) -> Bool {
        artistIndex(name: name, browseId: browseId) != nil
    }

    public func toggleFollow(name: String, browseId: String?, thumbnailURL: URL?) {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else { return }
        let trimmedBrowseId = browseId?.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedBrowseId = (trimmedBrowseId?.isEmpty == false) ? trimmedBrowseId : nil

        if let index = artistIndex(name: trimmedName, browseId: resolvedBrowseId) {
            followedArtists.remove(at: index)
        } else {
            let id = resolvedBrowseId ?? "artist-\(Self.normalized(trimmedName))"
            followedArtists.insert(
                SavedArtist(
                    id: id,
                    browseId: resolvedBrowseId,
                    name: trimmedName,
                    thumbnailURL: thumbnailURL
                ),
                at: 0
            )
        }
        scheduleSave()
    }

    private func artistIndex(name: String, browseId: String?) -> Int? {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else { return nil }
        let trimmedBrowseId = browseId?.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedBrowseId = (trimmedBrowseId?.isEmpty == false) ? trimmedBrowseId : nil
        let normalizedName = Self.normalized(trimmedName)

        return followedArtists.firstIndex { artist in
            if let resolvedBrowseId, artist.browseId == resolvedBrowseId {
                return true
            }
            if artist.id == "artist-\(normalizedName)" {
                return true
            }
            return Self.normalized(artist.name) == normalizedName
        }
    }

    private static func normalized(_ text: String) -> String {
        text.folding(
            options: [.caseInsensitive, .diacriticInsensitive],
            locale: Locale(identifier: "es")
        )
        .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Persistencia

    private static func defaultFileURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory())
                .appendingPathComponent("Library", isDirectory: true)
                .appendingPathComponent("Application Support", isDirectory: true)
        return base
            .appendingPathComponent("Musicphile", isDirectory: true)
            .appendingPathComponent("library.json")
    }

    private func loadFromDisk() {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        do {
            let data = try Data(contentsOf: fileURL)
            let stored = try JSONDecoder().decode(StoredLibrary.self, from: data)
            likedSongs = stored.likedSongs
            savedAlbums = stored.savedAlbums
            followedArtists = stored.followedArtists
        } catch {
            likedSongs = []
            savedAlbums = []
            followedArtists = []
            Self.logger.error(
                "No se pudo cargar la biblioteca: \(error.localizedDescription, privacy: .public)"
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
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let stored = StoredLibrary(
                likedSongs: likedSongs,
                savedAlbums: savedAlbums,
                followedArtists: followedArtists
            )
            let data = try encoder.encode(stored)
            try data.write(to: fileURL, options: [.atomic])
        } catch {
            Self.logger.error(
                "No se pudo guardar la biblioteca: \(error.localizedDescription, privacy: .public)"
            )
        }
    }
}
