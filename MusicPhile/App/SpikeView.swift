import SwiftUI
import MusicphileCore

struct SpikeView: View {
    private enum SearchState {
        case idle
        case loading
        case loaded([Track])
        case empty(String)
        case failed(MusicphileError)
    }

    let client: InnerTubeClient
    let playback: PlaybackService

    @State private var query = "Michael Jackson"
    @State private var searchState: SearchState = .idle
    @State private var searchTask: Task<Void, Never>?
    @State private var diagnosticText: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                TextField("Buscar", text: $query)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { search() }
                Button("Buscar") { search() }
            }

            if let diagnosticText {
                Text(diagnosticText).foregroundStyle(.secondary).font(.caption)
            }

            Text("Resultados")
                .font(.headline)

            searchContent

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
                            CachedImage(
                                url: entry.track.thumbnailURL,
                                size: 36,
                                cornerRadius: 5
                            )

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

            if let playbackError = playback.playbackError {
                StatusMessageView(
                    error: playbackError,
                    prefix: "Error: ",
                    actionTitle: "Siguiente pista",
                    action: {
                        Task { await playback.next() }
                    }
                )
            } else if playback.status == "Cargando…" {
                StatusMessageView(loading: "Cargando…")
            } else {
                Text(playback.status)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding()
        .frame(minWidth: 640, minHeight: 680)
        .onDisappear {
            searchTask?.cancel()
            searchTask = nil
        }
    }

    @ViewBuilder
    private var searchContent: some View {
        switch searchState {
        case .idle:
            StatusMessageView(info: "Escribe una búsqueda para empezar.")
                .frame(minHeight: 140)
        case .loading:
            StatusMessageView(loading: "Buscando…")
                .frame(minHeight: 140)
        case .loaded(let tracks):
            List(tracks) { track in
                Button {
                    if let index = tracks.firstIndex(where: { $0.id == track.id }) {
                        Task { await playback.play(tracks, startingAt: index) }
                    }
                } label: {
                    HStack(spacing: 10) {
                        CachedImage(
                            url: track.thumbnailURL,
                            size: 44,
                            cornerRadius: 6
                        )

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
        case .empty(let query):
            StatusMessageView(
                error: .noResults(query: query),
                actionTitle: "Reintentar",
                action: { search() }
            )
            .frame(minHeight: 140)
        case .failed(let error):
            StatusMessageView(
                error: error,
                actionTitle: "Reintentar",
                action: { search() }
            )
            .frame(minHeight: 140)
        }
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

    private func search() {
        searchTask?.cancel()
        let requestedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        searchState = .loading
        diagnosticText = nil

        searchTask = Task {
            do {
                let result = try await client.search(requestedQuery)
                guard !Task.isCancelled else { return }
                if result.tracks.isEmpty {
                    searchState = .empty(requestedQuery)
                } else {
                    searchState = .loaded(result.tracks)
                    diagnosticText = result.skipped > 0
                        ? "\(result.skipped) elementos descartados por no tener videoId."
                        : nil
                }
            } catch is CancellationError {
                return
            } catch let error as MusicphileError {
                guard !Task.isCancelled else { return }
                if case .noResults = error {
                    searchState = .empty(requestedQuery)
                } else {
                    searchState = .failed(error)
                }
            } catch {
                guard !Task.isCancelled else { return }
                searchState = .failed(MusicphileError(from: error, query: requestedQuery))
            }
        }
    }
}
