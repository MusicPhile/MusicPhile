import SwiftUI
import MusicphileCore

/// Detalle plano de una playlist cargada con `/browse` + `PlaylistParser`.
struct PlaylistDetailView: View {
    let client: InnerTubeClient
    let playback: PlaybackService
    let libraryStore: LibraryStore
    let browseId: String
    var tracks: [Track] = []

    @State private var loadState: LoadState = .loading
    @State private var reloadID = 0

    private enum LoadState {
        case loading
        case loaded(PlaylistSummary)
        case structureMismatch
        case failed(MusicphileError)
    }

    var body: some View {
        content
            .frame(minWidth: 480, minHeight: 420)
            .task(id: reloadID) {
                await loadPlaylist()
            }
    }

    @ViewBuilder
    private var content: some View {
        switch loadState {
        case .loading:
            StatusMessageView(loading: "Cargando playlist…")
        case .failed(let error):
            StatusMessageView(
                error: error,
                actionTitle: "Reintentar"
            ) { reloadID += 1 }
        case .structureMismatch:
            StatusMessageView(
                info: "No pudimos cargar esta playlist.",
                actionTitle: "Reintentar"
            ) { reloadID += 1 }
        case .loaded(let playlist):
            playlistContent(playlist)
        }
    }

    private func playlistContent(_ playlist: PlaylistSummary) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .top, spacing: 20) {
                    CachedImage(
                        url: playlist.thumbnailURL,
                        size: 200,
                        cornerRadius: 8
                    )

                    VStack(alignment: .leading, spacing: 6) {
                        Text(playlist.title)
                            .font(.headline)
                            .lineLimit(2)

                        if let owner = playlist.owner, !owner.isEmpty {
                            Text(owner)
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }

                        HStack(spacing: 8) {
                            if let count = playlist.trackCount {
                                Text("\(count) pistas")
                            }
                            if let duration = playlist.duration, duration > 0 {
                                Text(Self.durationText(duration))
                            }
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Spacer(minLength: 0)
                }

                Divider()

                if tracks.isEmpty {
                    StatusMessageView(info: "La lista de pistas de esta playlist no está disponible.")
                        .frame(maxWidth: .infinity, minHeight: 120)
                } else {
                    let likedTrackIDs = Set(libraryStore.likedSongs.map(\.id))
                    TrackTable(
                        tracks: tracks,
                        currentTrackID: playback.nowPlaying?.id,
                        currentDuration: playback.duration,
                        onPlay: { index, _ in
                            guard tracks.indices.contains(index) else { return }
                            Task { await playback.play(tracks, startingAt: index) }
                        },
                        likedTrackIDs: likedTrackIDs,
                        onToggleLike: { track in
                            libraryStore.toggleLike(track)
                        }
                    )
                }
            }
            .padding(24)
        }
    }

    @MainActor
    private func loadPlaylist() async {
        let normalized = browseId.hasPrefix("VL") ? browseId : "VL\(browseId)"
        do {
            let json = try await client.browseAlbum(browseId: normalized)
            guard !Task.isCancelled else { return }
            guard let playlist = PlaylistParser.parse(from: json) else {
                loadState = .structureMismatch
                return
            }
            loadState = .loaded(playlist)
        } catch is CancellationError {
            return
        } catch let error as MusicphileError {
            guard !Task.isCancelled else { return }
            loadState = .failed(error)
        } catch {
            guard !Task.isCancelled else { return }
            loadState = .failed(MusicphileError(from: error))
        }
    }

    private static func durationText(_ seconds: TimeInterval) -> String {
        let totalMinutes = max(1, Int(seconds.rounded()) / 60)
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        if hours > 0 {
            return "\(hours) h \(minutes) min"
        }
        return "\(minutes) min"
    }
}
