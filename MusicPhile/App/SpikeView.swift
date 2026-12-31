import SwiftUI
import MusicphileCore
import os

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
    @ObservedObject var playback: PlaybackService
    @ObservedObject var history: PlayHistory
    @ObservedObject var libraryStore: LibraryStore
    @ObservedObject var playlistStore: UserPlaylistStore

    @State private var selection: SidebarSection? = .home
    @State private var path = NavigationPath()
    @StateObject private var library = LibraryModel()
    @State private var query = ""
    @State private var searchState: SearchScreenState = .idle
    @State private var searchTask: Task<Void, Never>?
    /// Consulta de los resultados mostrados, para los mensajes de vacío.
    @State private var lastQuery = ""
    @State private var isQueuePresented = false
    @State private var isWelcomePresented = false
    @State private var windowWidth: CGFloat = 0
    private static let searchLogger = Logger(subsystem: "com.musicphile", category: "search")

    var body: some View {
        GeometryReader { geo in
            NavigationSplitView(columnVisibility: .constant(.all)) {
                Sidebar(selection: $selection)
            } detail: {
                HStack(spacing: 0) {
                    detailContent
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

                    if isQueuePresented {
                        Divider()
                        QueueView(playback: playback)
                            .frame(width: 300)
                            .frame(maxHeight: .infinity)
                            .transition(.move(edge: .trailing).combined(with: .opacity))
                    }
                }
                .animation(.easeOut(duration: 0.25), value: isQueuePresented)
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    BottomPlayerBar(playback: playback, isQueuePresented: $isQueuePresented)
                }
            }
            .toolbar {
                ToolbarItem(placement: .principal) {
                    toolbarSearchField
                }
            }
            .toolbar(removing: .sidebarToggle)
            .toolbarBackground(.hidden, for: .windowToolbar)
            .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
            .background(WindowTitlebarConfigurator().frame(width: 0, height: 0))
            .background(SpaceKeyMonitor(onSpace: { playback.togglePlayPause() }).frame(width: 0, height: 0))
            .background(keyboardShortcuts)
            .navigationTitle("")
            .frame(minWidth: 960, minHeight: 640)
            .task {
                await loadCatalog()
            }
            .task {
                await prepareWelcome()
            }
            .sheet(isPresented: $isWelcomePresented, onDismiss: {
                AppState.shared.markWelcomeSeen()
            }) {
                WelcomeView(appState: AppState.shared)
            }
            .onChange(of: query) { _, newValue in
                handleQueryChange(newValue)
            }
            .onChange(of: selection) { _, _ in
                path = NavigationPath()
            }
            .onDisappear {
                searchTask?.cancel()
                searchTask = nil
            }
            .onAppear {
                windowWidth = geo.size.width
            }
            .onChange(of: geo.size.width) { _, newValue in
                windowWidth = newValue
            }
        }
    }

    private var detailContent: some View {
        NavigationStack(path: $path) {
            ContentArea(
                client: client,
                playback: playback,
                library: library,
                history: history,
                libraryStore: libraryStore,
                playlistStore: playlistStore,
                selection: selection ?? .home,
                searchState: searchState,
                lastQuery: lastQuery,
                onSearch: search
            )
            .navigationDestination(for: AlbumRoute.self) { route in
                AlbumDetailView(
                    client: client,
                    playback: playback,
                    libraryStore: libraryStore,
                    albumBrowseId: route.browseId,
                    onLoad: { album in
                        library.ingest(album: album)
                    }
                )
            }
            .navigationDestination(for: PlaylistRoute.self) { route in
                PlaylistDetailView(
                    client: client,
                    playback: playback,
                    libraryStore: libraryStore,
                    browseId: route.browseId
                )
            }
            .navigationDestination(for: ArtistRoute.self) { route in
                ArtistDetailView(
                    client: client,
                    playback: playback,
                    libraryStore: libraryStore,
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
    }

    @ViewBuilder
    private var keyboardShortcuts: some View {
        Group {
            Button("") { Task { await playback.next() } }
                .keyboardShortcut(.rightArrow, modifiers: .command)
            Button("") { Task { await playback.previous() } }
                .keyboardShortcut(.leftArrow, modifiers: .command)
        }
        .opacity(0)
        .frame(width: 0, height: 0)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var toolbarSearchField: some View {
        ToolbarSearchField(
            query: $query,
            width: 480,
            onSubmit: submitSearch,
            onQueryChange: handleQueryChange
        )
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

    @MainActor
    private func prepareWelcome() async {
        let shouldPresent = await AppState.shared.shouldPresentWelcome()
        guard !Task.isCancelled else { return }
        if shouldPresent {
            isWelcomePresented = true
        }
    }

    private func handleQueryChange(_ newValue: String) {
        let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            searchTask?.cancel()
            searchTask = nil
            searchState = .idle
            lastQuery = ""
            return
        }
        submitSearch()
    }

    private func submitSearch() {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            searchTask?.cancel()
            searchTask = nil
            searchState = .idle
            lastQuery = ""
            return
        }
        selection = .search
        search()
    }

    private func search() {
        searchTask?.cancel()
        let requestedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        searchState = .loading
        lastQuery = requestedQuery

        searchTask = Task {
            do {
                let result = try await client.search(requestedQuery)
                guard !Task.isCancelled else { return }
                library.ingest(items: result.items)
                searchState = .loaded(result.items)
                if result.skipped > 0 {
                    Self.searchLogger.info("\(result.skipped) elementos descartados por no tener categoría ni videoId.")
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

/// Campo de búsqueda de la barra superior como vista independiente para que
/// mantenga su instancia (y el foco del teclado) cuando `SpikeView` se
/// reconstruye por cada cambio de `query`. Sin esto, el `TextField` pierde el
/// foco al escribir y solo permite introducir letra por letra.
struct ToolbarSearchField: View {
    @Binding var query: String
    @FocusState private var isFocused: Bool
    let width: CGFloat
    let onSubmit: () -> Void
    let onQueryChange: (String) -> Void

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)

            ZStack(alignment: .center) {
                if query.isEmpty && !isFocused {
                    Text("MusicPhile")
                        .font(.headline)
                        .foregroundStyle(.secondary)
                        .allowsHitTesting(false)
                }
                TextField("", text: $query, prompt: Text(""))
                    .id("toolbarSearchTextField")
                    .textFieldStyle(.plain)
                    .font(.body)
                    .focused($isFocused)
                    .onSubmit { onSubmit() }
                    .accessibilityLabel("Buscar")
                    .transaction { $0.disablesAnimations = true }
            }

            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Borrar búsqueda")
            }
        }
        .padding(.horizontal, 10)
        .frame(width: width, height: 30)
        .fixedSize(horizontal: true, vertical: false)
        .layoutPriority(1)
        .background(Color.primary.opacity(0.06), in: Capsule())
        .overlay(
            Capsule()
                .strokeBorder(Color.primary.opacity(0.12), lineWidth: 1)
        )
        .onChange(of: query) { _, newValue in
            onQueryChange(newValue)
        }
    }
}

/// Monitor local único para capturar la tecla Espacio fuera de campos de texto.
private struct SpaceKeyMonitor: NSViewRepresentable {
    let onSpace: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onSpace: onSpace)
    }

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        context.coordinator.start()
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        context.coordinator.onSpace = onSpace
    }

    static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) {
        coordinator.stop()
    }

    final class Coordinator {
        var onSpace: () -> Void
        private var monitor: Any?

        init(onSpace: @escaping () -> Void) {
            self.onSpace = onSpace
        }

        func start() {
            guard monitor == nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard event.keyCode == 49, event.modifierFlags.intersection([.command, .control, .option]).isEmpty else {
                    return event
                }
                if let responder = event.window?.firstResponder,
                   responder is NSTextField || responder is NSTextView {
                    return event
                }
                self?.onSpace()
                return nil
            }
        }

        func stop() {
            if let monitor {
                NSEvent.removeMonitor(monitor)
                self.monitor = nil
            }
        }
    }
}
