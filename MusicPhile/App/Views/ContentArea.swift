import SwiftUI
import MusicphileCore

/// Área central de la ventana. Cambia de contenido según la sección elegida en
/// la barra lateral sin modificar la lógica de reproducción ni de datos.
struct ContentArea: View {
    let client: InnerTubeClient
    let playback: PlaybackService
    let library: LibraryModel
    let selection: SidebarSection
    @Binding var query: String
    @Binding var selectedFilter: SearchFilter
    let searchState: SearchScreenState
    let lastQuery: String
    let diagnosticText: String?
    let onSearch: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(selection.title)
                    .font(.headline)
                Spacer(minLength: 0)
            }

            content
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    @ViewBuilder
    private var content: some View {
        switch selection {
        case .home:
            HomeContentView(client: client, library: library, playback: playback)
        case .radio:
            StatusMessageView(info: "Radio estará disponible próximamente.")
                .frame(maxWidth: .infinity, minHeight: 140)
        case .recent:
            StatusMessageView(info: "Aún no hay elementos recientes.")
                .frame(maxWidth: .infinity, minHeight: 140)
        case .songs:
            LibrarySongsView(library: library, playback: playback)
        case .albums:
            LibraryAlbumsView(library: library)
        case .artists:
            LibraryArtistsView(library: library)
        case .store:
            StoreView()
        case .allPlaylists:
            LibraryPlaylistsView(library: library)
        case .search:
            SearchResultsView(
                state: searchState,
                query: $query,
                selectedFilter: $selectedFilter,
                lastQuery: lastQuery,
                diagnosticText: diagnosticText,
                playback: playback,
                onSearch: onSearch
            )
        }
    }
}
