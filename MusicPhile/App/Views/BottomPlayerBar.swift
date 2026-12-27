import SwiftUI
import MusicphileCore

/// Barra de reproducción flotante dentro de la columna de detalle.
struct BottomPlayerBar: View {
    let playback: PlaybackService
    @Binding var isQueuePresented: Bool

    @State private var isVolumePresented = false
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
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
