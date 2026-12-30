import SwiftUI
import MusicphileCore

/// Barra superior de reproducción, pensada para colocarse dentro de `.toolbar`.
struct PlayerBar: View {
    @ObservedObject var playback: PlaybackService
    @Binding var query: String
    let onSubmit: () -> Void

    var body: some View {
        GlassGroup(spacing: 12) {
            HStack(spacing: 12) {
                transportControls
                trackInfo
                progressSection
                Spacer(minLength: 4)
                searchField
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .glassSurface(cornerRadius: 16)
        }
    }

    private var transportControls: some View {
        HStack(spacing: 6) {
            Button {
                Task { await playback.previous() }
            } label: {
                Image(systemName: "backward.fill")
                    .frame(width: 26, height: 26)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(playback.queue.entries.isEmpty)
            .help("Anterior")

            Button {
                playback.togglePlayPause()
            } label: {
                Image(systemName: playback.isPlaying ? "pause.fill" : "play.fill")
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(playback.queue.currentEntry == nil)
            .help(playback.isPlaying ? "Pausa" : "Reproducir")

            Button {
                Task { await playback.next() }
            } label: {
                Image(systemName: "forward.fill")
                    .frame(width: 26, height: 26)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(playback.queue.entries.isEmpty)
            .help("Siguiente")
        }
        .font(.system(size: 13, weight: .semibold))
    }

    private var trackInfo: some View {
        HStack(spacing: 8) {
            CachedImage(
                url: playback.nowPlaying?.thumbnailURL,
                size: 40,
                cornerRadius: 6
            )

            VStack(alignment: .leading, spacing: 2) {
                Text(playback.nowPlaying?.title ?? "Nada reproduciéndose")
                    .font(.callout)
                    .fontWeight(.medium)
                    .lineLimit(1)
                Text(subtitleText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(width: 150, alignment: .leading)
        }
    }

    private var subtitleText: String {
        if let artist = playback.nowPlaying?.artist, !artist.isEmpty {
            return artist
        }
        return playback.status
    }

    private var progressSection: some View {
        let duration = playback.duration
        let current = duration > 0 ? min(max(playback.currentTime, 0), duration) : 0
        return VStack(alignment: .leading, spacing: 3) {
            ProgressView(value: current, total: max(duration, 1))
                .progressViewStyle(.linear)
            HStack(spacing: 8) {
                Text(Self.timeText(current))
                Spacer()
                Text(duration > 0 ? "-\(Self.timeText(max(0, duration - current)))" : "--:--")
            }
            .font(.caption2)
            .monospacedDigit()
            .foregroundStyle(.secondary)
        }
        .frame(minWidth: 160, idealWidth: 260, maxWidth: .infinity)
    }

    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.caption)
                .foregroundStyle(.secondary)
            TextField("Buscar", text: $query)
                .textFieldStyle(.plain)
                .font(.callout)
                .onSubmit { onSubmit() }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .frame(width: 200)
        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private static func timeText(_ seconds: TimeInterval) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "0:00" }
        let total = Int(seconds.rounded(.down))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%d:%02d", minutes, secs)
    }
}
