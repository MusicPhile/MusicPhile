import SwiftUI
import MusicphileCore

/// Detalle plano de una playlist cargada con `/browse` + `PlaylistParser`.
struct PlaylistDetailView: View {
    let client: InnerTubeClient
    @ObservedObject var playback: PlaybackService
    @ObservedObject var libraryStore: LibraryStore
    let browseId: String

    @State private var loadState: LoadState = .loading
    @State private var reloadID = 0

    private enum LoadState {
        case loading
        case loaded(PlaylistSummary)
        case empty
        case failed(MusicphileError)
    }

    var body: some View {
        content
            .frame(minWidth: 480, minHeight: 420)
            .animation(.easeOut(duration: 0.25), value: loadPhase)
            .task(id: reloadID) {
                await loadPlaylist()
            }
    }

    private var loadPhase: LoadPhase {
        switch loadState {
        case .loading: return .loading
        case .loaded: return .loaded
        case .empty, .failed: return .message
        }
    }

    @ViewBuilder
    private var content: some View {
        switch loadState {
        case .loading:
            DelayedLoading(message: "Cargando playlist…")
                .transition(.opacity)
        case .failed(let error):
            StatusMessageView(
                error: error,
                actionTitle: "Reintentar"
            ) { reloadID += 1 }
            .transition(.opacity)
        case .empty:
            StatusMessageView(
                info: "Esta lista no está disponible.",
                actionTitle: "Reintentar"
            ) { reloadID += 1 }
            .transition(.opacity)
        case .loaded(let playlist):
            playlistContent(playlist)
                .transition(.opacity)
        }
    }

    private func playlistContent(_ playlist: PlaylistSummary) -> some View {
        let tracks = playlist.tracks
        return ScrollView {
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

                        Button("Reproducir") {
                            guard !tracks.isEmpty else { return }
                            Task { await playback.play(tracks, startingAt: 0) }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(tracks.isEmpty)
                        .padding(.top, 4)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Spacer(minLength: 0)
                }

                Divider()

                if tracks.isEmpty {
                    StatusMessageView(info: "Esta playlist no tiene canciones disponibles.")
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
        loadState = .loading
        let normalized = browseId.hasPrefix("VL") ? browseId : "VL\(browseId)"
        do {
            let json = try await client.browseAlbum(browseId: normalized)
            guard !Task.isCancelled else { return }
            guard let playlist = PlaylistParser.parse(from: json) else {
                loadState = .empty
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
