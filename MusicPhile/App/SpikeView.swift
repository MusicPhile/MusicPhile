import SwiftUI
import MusicphileCore

enum SearchScreenState {
    case idle
    case loading
    case loaded([SearchItem])
    case empty(String)
    case failed(MusicphileError)
}

/// Raíz de la ventana: barra lateral, área central y barra superior en `.toolbar`.
struct SpikeView: View {
    let client: InnerTubeClient
    let playback: PlaybackService

    @State private var selection: SidebarSection? = .home
    @State private var library = LibraryModel()
    @State private var query = "Michael Jackson"
    @State private var searchState: SearchScreenState = .idle
    @State private var searchTask: Task<Void, Never>?
    @State private var diagnosticText: String?
    @State private var selectedFilter: SearchFilter = .all
    /// Consulta de los resultados mostrados, para los mensajes de vacío.
    @State private var lastQuery = ""
    @State private var isQueuePresented = false

    var body: some View {
        NavigationSplitView(columnVisibility: .constant(.all)) {
            Sidebar(selection: $selection)
        } detail: {
            detailContent
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .overlay(alignment: .bottom) {
                    BottomPlayerBar(playback: playback, isQueuePresented: $isQueuePresented)
                }
                .inspector(isPresented: $isQueuePresented) {
                    QueueView(playback: playback)
                        .frame(minWidth: 300, minHeight: 420)
                }
        }
        .toolbar(removing: .sidebarToggle)
        .navigationTitle("")
        .frame(minWidth: 900, minHeight: 600)
        .task {
            await loadCatalog()
        }
        .onDisappear {
            searchTask?.cancel()
            searchTask = nil
        }
    }

    private var detailContent: some View {
        ContentArea(
            client: client,
            playback: playback,
            library: library,
            selection: selection ?? .home,
            query: $query,
            selectedFilter: $selectedFilter,
            searchState: searchState,
            lastQuery: lastQuery,
            diagnosticText: diagnosticText,
            onSearch: search
        )
        .navigationDestination(for: String.self) { browseId in
            AlbumDetailView(
                client: client,
                playback: playback,
                albumBrowseId: browseId,
                onLoad: { album in
                    library.ingest(album: album)
                }
            )
        }
        .navigationDestination(for: PlaylistRoute.self) { route in
            PlaylistDetailView(
                client: client,
                playback: playback,
                browseId: route.browseId
            )
        }
        .navigationDestination(for: ArtistRoute.self) { route in
            ArtistDetailView(
                client: client,
                playback: playback,
                name: route.name,
                browseId: route.browseId,
                thumbnailURL: route.thumbnailURL,
                songs: library.songs
                    .map(\.track)
                    .filter { $0.artist.localizedCaseInsensitiveCompare(route.name) == .orderedSame }
            )
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            playbackBanner
        }
    }

    @ViewBuilder
    private var playbackBanner: some View {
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
        }
    }

    @MainActor
    private func loadCatalog() async {
        await library.loadHomeIfNeeded(client: client)
        await library.loadStarterCatalogIfNeeded(client: client, query: query)
    }

    private func submitSearch() {
        selection = .search
        search()
    }

    private func search() {
        searchTask?.cancel()
        let requestedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        searchState = .loading
        diagnosticText = nil
        lastQuery = requestedQuery
        // «Todo» es la búsqueda sin filtro; con filtro activo el cliente
        // acepta listas vacías (la interfaz muestra el mensaje por tipo).
        let activeFilter = selectedFilter == .all ? nil : selectedFilter

        searchTask = Task {
            do {
                let result = try await client.search(requestedQuery, filter: activeFilter)
                guard !Task.isCancelled else { return }
                library.ingest(items: result.items)
                searchState = .loaded(result.items)
                diagnosticText = result.skipped > 0
                    ? "\(result.skipped) elementos descartados por no tener categoría ni videoId."
                    : nil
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
