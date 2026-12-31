import SwiftUI
import MusicphileCore

/// Tabla plana de pistas con filas de 28 pt. El doble clic reproduce en el
/// contexto de las pistas visibles.
struct TrackTable: View {
    let tracks: [Track]
    let albumTitle: String?
    let albumTitleForTrack: ((Int, Track) -> String?)?
    let currentTrackID: String?
    let currentDuration: TimeInterval?
    let onPlay: (Int, Track) -> Void
    let onPlayNext: ((Track) -> Void)?
    let onAddToQueue: ((Track) -> Void)?
    let likedTrackIDs: Set<String>
    let onToggleLike: ((Track) -> Void)?
    let playlistStore: UserPlaylistStore?

    @State private var selectedIndex: Int?

    init(
        tracks: [Track],
        albumTitle: String? = nil,
        albumTitleForTrack: ((Int, Track) -> String?)? = nil,
        currentTrackID: String? = nil,
        currentDuration: TimeInterval? = nil,
        onPlay: @escaping (Int, Track) -> Void,
        onPlayNext: ((Track) -> Void)? = nil,
        onAddToQueue: ((Track) -> Void)? = nil,
        likedTrackIDs: Set<String> = [],
        onToggleLike: ((Track) -> Void)? = nil,
        playlistStore: UserPlaylistStore? = nil
    ) {
        self.tracks = tracks
        self.albumTitle = albumTitle
        self.albumTitleForTrack = albumTitleForTrack
        self.currentTrackID = currentTrackID
        self.currentDuration = currentDuration
        self.onPlay = onPlay
        self.onPlayNext = onPlayNext
        self.onAddToQueue = onAddToQueue
        self.likedTrackIDs = likedTrackIDs
        self.onToggleLike = onToggleLike
        self.playlistStore = playlistStore
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            LazyVStack(spacing: 0) {
                ForEach(Array(tracks.enumerated()), id: \.offset) { index, track in
                    row(index: index, track: track)
                }
            }
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Text("Título")
                .frame(maxWidth: .infinity, alignment: .leading)
            Text("Artista")
                .frame(width: 150, alignment: .leading)
            Text("Álbum")
                .frame(width: 150, alignment: .leading)
            Text("Duración")
                .frame(width: 56, alignment: .trailing)
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 8)
        .frame(height: 24)
    }

    private func row(index: Int, track: Track) -> some View {
        let isCurrent = currentTrackID == track.id
        let isSelected = selectedIndex == index
        let resolvedAlbum = albumTitleForTrack?(index, track) ?? albumTitle

        return HStack(spacing: 12) {
            Text(track.title)
                .font(.callout)
                .fontWeight(isCurrent ? .semibold : .regular)
                .foregroundStyle(isCurrent ? Color.accentColor : Color.primary)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)

            Text(Self.display(track.artist))
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .frame(width: 150, alignment: .leading)

            Text(Self.display(resolvedAlbum))
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .frame(width: 150, alignment: .leading)

            Text(durationText(isCurrent: isCurrent))
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 56, alignment: .trailing)
        }
        .padding(.horizontal, 8)
        .frame(height: 28)
        .background(isSelected ? Color.accentColor.opacity(0.10) : Color.clear)
        .contentShape(Rectangle())
        .onTapGesture {
            selectedIndex = index
        }
        .highPriorityGesture(
            TapGesture(count: 2).onEnded {
                onPlay(index, track)
            }
        )
        .contextMenu {
            if let onPlayNext {
                Button("Reproducir a continuación") { onPlayNext(track) }
            }
            if let onAddToQueue {
                Button("Añadir a la cola") { onAddToQueue(track) }
            }
            if let onToggleLike {
                Button(likedTrackIDs.contains(track.id) ? "Quitar me gusta" : "Me gusta") {
                    onToggleLike(track)
                }
            }
            if let playlistStore, !track.id.isEmpty {
                Menu("Añadir a playlist") {
                    ForEach(playlistStore.playlists) { playlist in
                        Button(playlist.name) {
                            playlistStore.addTrack(track, to: playlist.id)
                        }
                    }
                    if !playlistStore.playlists.isEmpty {
                        Divider()
                    }
                    Button("Nueva playlist…") {
                        if let created = playlistStore.createPlaylist(name: "Nueva playlist") {
                            playlistStore.addTrack(track, to: created.id)
                        }
                    }
                }
            }
            Button("Reproducir") { onPlay(index, track) }
        }
        .help("Doble clic para reproducir")
    }

    private func durationText(isCurrent: Bool) -> String {
        guard isCurrent, let currentDuration, currentDuration > 0 else { return "—" }
        let total = Int(currentDuration.rounded(.down))
        let minutes = total / 60
        let seconds = total % 60
        return String(format: "%d:%02d", minutes, seconds)
    }

    private static func display(_ text: String?) -> String {
        guard let text else { return "—" }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "—" : trimmed
    }
}
