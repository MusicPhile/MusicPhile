import SwiftUI
import MusicphileCore

/// Barra de reproducción flotante dentro de la columna de detalle.
struct BottomPlayerBar: View {
    @ObservedObject var playback: PlaybackService
    @Binding var isQueuePresented: Bool

    @State private var isVolumePresented = false
    @State private var scrubFraction: Double?
    @AppStorage("playbackVolume") private var volume: Double = 0.7

    var body: some View {
        Group {
            if #available(macOS 26.0, *) {
                barContent
                    .glassSurface(cornerRadius: 32)
            } else {
                barContent
                    .background(.ultraThinMaterial, in: Capsule())
            }
        }
        .clipShape(Capsule())
        .padding(.horizontal, 24)
        .padding(.bottom, 16)
        .onAppear {
            playback.setVolume(volume)
        }
        .onChange(of: volume) { _, newValue in
            playback.setVolume(newValue)
        }
    }

    private var barContent: some View {
        HStack(spacing: 14) {
            transportControls
            trackInfo
                .frame(maxWidth: .infinity, alignment: .leading)
            actionControls
        }
        .padding(.horizontal, 16)
        .frame(height: 64)
    }

    // MARK: - Transporte

    private var transportControls: some View {
        HStack(spacing: 12) {
            Button {
                playback.toggleShuffle()
            } label: {
                Image(systemName: "shuffle")
            }
            .buttonStyle(.plain)
            .font(.system(size: 16, weight: .medium))
            .foregroundStyle(playback.queue.isShuffled ? Color.accentColor : Color.secondary)
            .help("Aleatorio")

            Button {
                Task { await playback.previous() }
            } label: {
                Image(systemName: "backward.fill")
            }
            .buttonStyle(.plain)
            .font(.system(size: 16, weight: .medium))
            .disabled(playback.queue.entries.isEmpty)
            .help("Anterior")

            Button {
                playback.togglePlayPause()
            } label: {
                Image(systemName: playback.isPlaying ? "pause.fill" : "play.fill")
                    .frame(width: 26, height: 26)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .font(.system(size: 22, weight: .semibold))
            .disabled(playback.queue.currentEntry == nil)
            .help(playback.isPlaying ? "Pausa" : "Reproducir")

            Button {
                Task { await playback.next() }
            } label: {
                Image(systemName: "forward.fill")
            }
            .buttonStyle(.plain)
            .font(.system(size: 16, weight: .medium))
            .disabled(playback.queue.entries.isEmpty)
            .help("Siguiente")

            Button {
                playback.cycleRepeatMode()
            } label: {
                Image(systemName: playback.queue.repeatMode == .one ? "repeat.1" : "repeat")
            }
            .buttonStyle(.plain)
            .font(.system(size: 16, weight: .medium))
            .foregroundStyle(playback.queue.repeatMode == .off ? Color.secondary : Color.accentColor)
            .help("Repetir")
        }
    }

    // MARK: - Pista actual

    private var trackInfo: some View {
        HStack(spacing: 10) {
            CachedImage(
                url: playback.nowPlaying?.thumbnailURL,
                size: 44,
                cornerRadius: 6
            )

            VStack(alignment: .leading, spacing: 2) {
                if let track = playback.nowPlaying {
                    Text(track.title)
                        .font(.headline)
                        .lineLimit(1)
                    // `Track` no expone el álbum; se muestra el artista disponible.
                    Text(track.artist.isEmpty ? "—" : track.artist)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                } else {
                    Text("No se está reproduciendo")
                        .font(.headline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                progressSection
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Progreso

    private var progressSection: some View {
        let duration = playback.duration
        let hasTrack = playback.nowPlaying != nil
        let isEnabled = hasTrack && duration > 0
        let elapsed = displayedTime(duration: duration)

        return VStack(alignment: .leading, spacing: 2) {
            GeometryReader { geometry in
                let width = geometry.size.width
                let fraction = displayedFraction(duration: duration)

                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.secondary.opacity(0.3))
                    Capsule()
                        .fill(.tint)
                        .frame(width: width * fraction)
                }
                .frame(height: 4)
                .frame(maxHeight: .infinity, alignment: .center)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            guard isEnabled, width > 0 else { return }
                            let raw = Double(value.location.x / width)
                            scrubFraction = min(max(raw, 0), 1)
                        }
                        .onEnded { value in
                            guard isEnabled, width > 0 else {
                                scrubFraction = nil
                                return
                            }
                            let raw = Double(value.location.x / width)
                            let fraction = min(max(raw, 0), 1)
                            playback.seek(to: fraction * duration)
                            scrubFraction = nil
                        }
                )
            }
            .frame(height: 12)

            HStack(spacing: 0) {
                Text(elapsedText(duration: duration, elapsed: elapsed))
                Spacer(minLength: 0)
                Text(remainingText(duration: duration, elapsed: elapsed))
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .monospacedDigit()
        }
        .disabled(!isEnabled)
        .opacity(hasTrack ? 1 : 0.55)
    }

    private func displayedTime(duration: Double) -> Double {
        guard playback.nowPlaying != nil, duration > 0 else { return 0 }
        if let scrubFraction {
            return min(max(scrubFraction, 0), 1) * duration
        }
        return min(max(playback.currentTime, 0), duration)
    }

    private func displayedFraction(duration: Double) -> CGFloat {
        guard playback.nowPlaying != nil, duration > 0 else { return 0 }
        if let scrubFraction {
            return CGFloat(min(max(scrubFraction, 0), 1))
        }
        return CGFloat(min(max(playback.currentTime / duration, 0), 1))
    }

    private func elapsedText(duration: Double, elapsed: Double) -> String {
        guard playback.nowPlaying != nil, duration > 0 else { return "--:--" }
        return Self.timeText(elapsed, duration: duration)
    }

    private func remainingText(duration: Double, elapsed: Double) -> String {
        guard playback.nowPlaying != nil, duration > 0 else { return "--:--" }
        let remaining = max(0, duration - elapsed)
        return "-\(Self.timeText(remaining, duration: duration))"
    }

    private static func timeText(_ seconds: Double, duration: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "--:--" }
        let total = Int(seconds.rounded(.down))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60
        if duration >= 3600 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%d:%02d", minutes, secs)
    }

    // MARK: - Acciones

    private var actionControls: some View {
        HStack(spacing: 14) {
            Button {
                // TODO: menú de opciones
            } label: {
                Image(systemName: "ellipsis")
            }
            .buttonStyle(.plain)
            .font(.system(size: 16))
            .help("Opciones")

            Button {
                // TODO: panel de letras
            } label: {
                Image(systemName: "quote.bubble")
            }
            .buttonStyle(.plain)
            .font(.system(size: 16))
            .disabled(true)
            .help("Letras")

            Button {
                isQueuePresented.toggle()
            } label: {
                Image(systemName: "list.bullet")
            }
            .buttonStyle(.plain)
            .font(.system(size: 16))
            .foregroundStyle(isQueuePresented ? Color.accentColor : Color.primary)
            .help("Cola")

            Button {
                isVolumePresented.toggle()
            } label: {
                Image(systemName: volumeSymbolName)
            }
            .buttonStyle(.plain)
            .font(.system(size: 16))
            .help("Volumen")
            .popover(isPresented: $isVolumePresented) {
                VStack(spacing: 8) {
                    Text("Volumen")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    // TODO: sincronizar con el volumen del sistema vía CoreAudio (opcional)
                    Slider(value: $volume, in: 0...1)
                        .frame(width: 120)
                        .accessibilityLabel("Volumen")
                }
                .padding(12)
            }
        }
    }

    private var volumeSymbolName: String {
        if volume <= 0 { return "speaker.slash" }
        if volume < 0.33 { return "speaker.wave.1" }
        if volume < 0.66 { return "speaker.wave.2" }
        return "speaker.wave.3"
    }
}
