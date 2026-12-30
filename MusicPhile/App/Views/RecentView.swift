import SwiftUI
import MusicphileCore

/// Vista de «Recientes»: historial de canciones que empezaron a sonar.
struct RecentView: View {
    @ObservedObject var history: PlayHistory
    @ObservedObject var playback: PlaybackService
    @ObservedObject var libraryStore: LibraryStore

    var body: some View {
        let entries = history.entries
        if entries.isEmpty {
            StatusMessageView(info: "Aún no hay elementos recientes.")
                .frame(maxWidth: .infinity, minHeight: 140)
        } else {
            let tracks = entries.map(\.track)
            let likedTrackIDs = Set(libraryStore.likedSongs.map(\.id))
            VStack(spacing: 0) {
                header
                Divider()
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                            row(
                                entry,
                                index: index,
                                tracks: tracks,
                                likedTrackIDs: likedTrackIDs
                            )
                        }
                    }
                    .padding(.bottom, 12)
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
            Text("Fecha")
                .frame(width: 120, alignment: .leading)
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 8)
        .frame(height: 24)
    }

    private func row(
        _ entry: PlayHistoryEntry,
        index: Int,
        tracks: [Track],
        likedTrackIDs: Set<String>
    ) -> some View {
        let track = entry.track
        let isCurrent = playback.nowPlaying?.id == track.id
        let album = entry.albumTitle?.trimmingCharacters(in: .whitespacesAndNewlines)
        let albumText = (album?.isEmpty == false) ? album ?? "—" : "—"

        return HStack(spacing: 12) {
            Text(track.title)
                .font(.callout)
                .fontWeight(isCurrent ? .semibold : .regular)
                .foregroundStyle(isCurrent ? Color.accentColor : Color.primary)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)

            Text(track.artist.isEmpty ? "—" : track.artist)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .frame(width: 150, alignment: .leading)

            Text(albumText)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .frame(width: 150, alignment: .leading)

            Text(RelativeDateText.string(for: entry.playedAt))
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .frame(width: 120, alignment: .leading)
        }
        .padding(.horizontal, 8)
        .frame(height: 28)
        .contentShape(Rectangle())
        .highPriorityGesture(
            TapGesture(count: 2).onEnded {
                guard tracks.indices.contains(index) else { return }
                Task { await playback.play(tracks, startingAt: index) }
            }
        )
        .contextMenu {
            Button(likedTrackIDs.contains(track.id) ? "Quitar me gusta" : "Me gusta") {
                libraryStore.toggleLike(track, albumTitle: entry.albumTitle)
            }
            // TODO: añadir pistas a playlist
            Button("Añadir a playlist") {}
                .disabled(true)
            Button("Reproducir") {
                guard tracks.indices.contains(index) else { return }
                Task { await playback.play(tracks, startingAt: index) }
            }
        }
        .help("Doble clic para reproducir")
    }
}

/// Formato relativo en español sin timers: se recalcula al redibujar la vista.
enum RelativeDateText {
    static func string(for date: Date, now: Date = Date()) -> String {
        let calendar = Calendar.current
        let seconds = max(0, now.timeIntervalSince(date))

        if seconds < 60 {
            return "hace un momento"
        }
        let minutes = Int(seconds / 60)
        if minutes < 60 {
            return "hace \(minutes) min"
        }
        if calendar.isDate(date, inSameDayAs: now) {
            let hours = minutes / 60
            return "hace \(hours) h"
        }
        if calendar.isDateInYesterday(date) {
            return "ayer"
        }

        let startDate = calendar.startOfDay(for: date)
        let startNow = calendar.startOfDay(for: now)
        let days = calendar.dateComponents([.day], from: startDate, to: startNow).day ?? 0
        if days > 1 && days < 7 {
            return "hace \(days) días"
        }

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "es_ES")
        formatter.dateStyle = .short
        formatter.timeStyle = .none
        return formatter.string(from: date)
    }
}
