import SwiftUI
import MusicphileCore

/// Panel de la cola de reproducción. Diseño plano: encabezado fijo, sección
/// «Reproduciendo ahora» y sección «A continuación» con filas de 52 pt.
///
/// Las secciones se derivan una sola vez por cambio de cola y la lista usa
/// `LazyVStack` dentro de `ScrollView`, así que solo se dibujan las filas
/// visibles y las carátulas se cargan de forma diferida mediante `CachedImage`.
struct QueueView: View {
    @ObservedObject var playback: PlaybackService

    private var entries: [QueueEntry] {
        playback.queue.entries
    }

    private var currentEntry: QueueEntry? {
        playback.queue.currentEntry
    }

    private var upcoming: [QueueEntry] {
        Array(entries.dropFirst())
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            controls

            if entries.isEmpty {
                StatusMessageView(info: "La cola está vacía.")
                    .frame(maxWidth: .infinity, minHeight: 200)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        if let current = currentEntry {
                            nowPlayingRow(current)
                                .padding(.horizontal, 20)
                        }

                        if !upcoming.isEmpty {
                            upcomingSection
                        }
                    }
                    .padding(.bottom, 24)
                }
            }
        }
    }

    // MARK: - Encabezado y controles

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text("Cola")
                    .font(.title3)
                Text("\(entries.count) canciones")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 24)
        .padding(.bottom, 20)
    }

    private var controls: some View {
        HStack(spacing: 14) {
            Button {
                playback.toggleShuffle()
            } label: {
                Label(
                    playback.queue.isShuffled ? "Aleatorio activado" : "Aleatorio",
                    systemImage: "shuffle"
                )
                .font(.caption)
                .foregroundStyle(playback.queue.isShuffled ? Color.accentColor : Color.secondary)
            }
            .buttonStyle(.plain)

            Button {
                playback.cycleRepeatMode()
            } label: {
                Label(repeatLabel, systemImage: repeatIcon)
                    .font(.caption)
                    .foregroundStyle(playback.queue.repeatMode == .off ? Color.secondary : Color.accentColor)
            }
            .buttonStyle(.plain)

            Spacer(minLength: 0)

            Button {
                Task { await playback.previous() }
            } label: {
                Image(systemName: "backward.fill")
                    .font(.callout)
            }
            .buttonStyle(.plain)
            .help("Anterior")

            Button {
                Task { await playback.next() }
            } label: {
                Image(systemName: "forward.fill")
                    .font(.callout)
            }
            .buttonStyle(.plain)
            .help("Siguiente")
        }
        .font(.caption)
        .padding(.horizontal, 20)
        .padding(.bottom, 10)
    }

    // MARK: - Reproduciendo ahora

    private func nowPlayingRow(_ entry: QueueEntry) -> some View {
        let track = entry.track
        return Button {
            Task { await playback.playEntry(entry) }
        } label: {
            HStack(spacing: 12) {
                CachedImage(
                    url: track.thumbnailURL,
                    size: 40,
                    cornerRadius: 6
                )

                VStack(alignment: .leading, spacing: 2) {
                    Text(track.title)
                        .font(.body)
                        .fontWeight(.semibold)
                        .foregroundStyle(Color.primary)
                        .lineLimit(1)
                    if !track.artist.isEmpty {
                        Text(track.artist)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.vertical, 8)
        .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
    }

    // MARK: - A continuación

    private var upcomingSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("A continuación")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 20)
                .padding(.top, 6)
                .padding(.bottom, 8)

            ForEach(Array(upcoming.enumerated()), id: \.offset) { _, entry in
                upcomingRow(entry)
                    .padding(.horizontal, 20)
            }
        }
    }

    private func upcomingRow(_ entry: QueueEntry) -> some View {
        let track = entry.track
        return Button {
            Task { await playback.playEntry(entry) }
        } label: {
            HStack(spacing: 12) {
                CachedImage(
                    url: track.thumbnailURL,
                    size: 36,
                    cornerRadius: 5
                )

                VStack(alignment: .leading, spacing: 2) {
                    Text(track.title)
                        .font(.body)
                        .foregroundStyle(Color.primary)
                        .lineLimit(1)
                    if !track.artist.isEmpty {
                        Text(track.artist)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .frame(height: 52)
    }

    // MARK: - Repetición

    private var repeatLabel: String {
        switch playback.queue.repeatMode {
        case .off: return "Repetir"
        case .all: return "Repetir: Todo"
        case .one: return "Repetir: Una"
        }
    }

    private var repeatIcon: String {
        playback.queue.repeatMode == .one ? "repeat.1" : "repeat"
    }
}
