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

            Text("Resultados")
                .font(.headline)

            List(results) { track in
                Button {
                    if let index = results.firstIndex(where: { $0.id == track.id }) {
                        Task { await playback.play(results, startingAt: index) }
                    }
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
                .contextMenu {
                    Button("Reproducir a continuación") {
                        playback.playNext(track)
                    }
                    Button("Añadir a la cola") {
                        playback.addToQueue(track)
                    }
                }
            }
            .frame(minHeight: 140)

            Divider()

            HStack {
                Text("Cola (\(playback.queue.entries.count))")
                    .font(.headline)
                Spacer()
                Button("Anterior") {
                    Task { await playback.previous() }
                }
                Button("Siguiente") {
                    Task { await playback.next() }
                }
                Button(playback.queue.isShuffled ? "Shuffle ✓" : "Shuffle") {
                    playback.toggleShuffle()
                }
                Button(repeatLabel) {
                    playback.cycleRepeatMode()
                }
            }

            if playback.queue.entries.isEmpty {
                Text("La cola está vacía.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 120, alignment: .center)
            } else {
                List(playback.queue.entries) { entry in
                    let isCurrent = playback.queue.currentEntry?.id == entry.id
                    Button {
                        Task { await playback.playEntry(entry) }
                    } label: {
                        HStack(spacing: 10) {
                            AsyncImage(url: entry.track.thumbnailURL) { image in
                                image.resizable().scaledToFill()
                            } placeholder: {
                                Color.gray.opacity(0.2)
                            }
                            .frame(width: 36, height: 36)
                            .clipShape(RoundedRectangle(cornerRadius: 5))

                            VStack(alignment: .leading) {
                                Text(entry.track.title)
                                    .fontWeight(isCurrent ? .semibold : .regular)
                                Text(entry.track.artist)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            Spacer()

                            Text(sectionLabel(entry.section))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(
                        isCurrent ? Color.accentColor.opacity(0.18) : Color.clear
                    )
                }
                .frame(minHeight: 180)
            }

            Divider()

            HStack {
                Text(playback.nowPlaying?.title ?? "Nada reproduciéndose")
                    .fontWeight(.semibold)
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
        .frame(minWidth: 640, minHeight: 680)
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
