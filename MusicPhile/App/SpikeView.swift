import SwiftUI
import MusicphileCore

struct SpikeView: View {
    let client: InnerTubeClient
    let playback: PlaybackService

    @State private var query = "daft punk"
    @State private var results: [Track] = []
    @State private var errorText: String?
    @State private var diagnosticText: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                TextField("Buscar", text: $query)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { Task { await search() } }
                Button("Buscar") { Task { await search() } }
            }

            if let errorText {
                Text(errorText).foregroundStyle(.red).font(.caption)
            }

            if let diagnosticText {
                Text(diagnosticText).foregroundStyle(.secondary).font(.caption)
            }

            List(results) { track in
                Button {
                    Task { await playback.play(track) }
                } label: {
                    HStack(spacing: 10) {
                        AsyncImage(url: track.thumbnailURL) { image in
                            image.resizable().scaledToFill()
                        } placeholder: {
                            Color.gray.opacity(0.2)
                        }
                        .frame(width: 44, height: 44)
                        .clipShape(RoundedRectangle(cornerRadius: 6))

                        VStack(alignment: .leading) {
                            Text(track.title)
                            Text(track.artist)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .buttonStyle(.plain)
            }

            Divider()

            HStack {
                Text(playback.nowPlaying?.title ?? "Nada reproduciéndose")
                    .lineLimit(1)
                Spacer()
                Button(playback.isPlaying ? "Pausa" : "Reproducir") {
                    playback.togglePlayPause()
                }
            }

            Text(playback.status)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding()
        .frame(minWidth: 600, minHeight: 520)
    }

    private func search() async {
        do {
            let result = try await client.search(query)
            results = result.tracks
            errorText = nil
            diagnosticText = result.skipped > 0
                ? "\(result.skipped) elementos descartados por no tener videoId."
                : nil
        } catch {
            results = []
            diagnosticText = nil
            errorText = "Búsqueda fallida: \(error.localizedDescription)"
        }
    }
}
