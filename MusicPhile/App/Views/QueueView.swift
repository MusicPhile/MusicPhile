import SwiftUI
import MusicphileCore

/// Vista central de la cola actual.
struct QueueView: View {
    let playback: PlaybackService

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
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
                }
                .buttonStyle(.plain)
                .help("Anterior")

                Button {
                    Task { await playback.next() }
                } label: {
                    Image(systemName: "forward.fill")
                }
                .buttonStyle(.plain)
                .help("Siguiente")
            }
            .font(.caption)

            if playback.queue.entries.isEmpty {
                StatusMessageView(info: "La cola está vacía.")
                    .frame(minHeight: 120)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(playback.queue.entries) { entry in
                            row(for: entry)
                            Divider()
                        }
                    }
                    .padding(.bottom, 12)
                }
            }
        }
    }

    private func row(for entry: QueueEntry) -> some View {
        let isCurrent = playback.queue.currentEntry?.id == entry.id
        return Button {
            Task { await playback.playEntry(entry) }
        } label: {
            HStack(spacing: 10) {
                CachedImage(
                    url: entry.track.thumbnailURL,
                    size: 36,
                    cornerRadius: 5
                )

                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.track.title)
                        .font(.callout)
                        .fontWeight(isCurrent ? .semibold : .regular)
                        .foregroundStyle(isCurrent ? Color.accentColor : Color.primary)
                        .lineLimit(1)
                    Text(entry.track.artist.isEmpty ? "—" : entry.track.artist)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 8)

                Text(sectionLabel(entry.section))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var repeatLabel: String {
        switch playback.queue.repeatMode {
        case .off:
            return "Repetir"
        case .all:
            return "Repetir: Todo"
        case .one:
            return "Repetir: Una"
        }
    }

    private var repeatIcon: String {
        playback.queue.repeatMode == .one ? "repeat.1" : "repeat"
    }

    private func sectionLabel(_ section: QueueSection) -> String {
        switch section {
        case .context:
            return "Contexto"
        case .user:
            return "En cola"
        case .autoplay:
            return "Auto"
        }
    }
}
