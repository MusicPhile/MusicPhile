import SwiftUI
import MusicphileCore

/// Área central de la ventana. Cambia de contenido según la sección elegida en
/// la barra lateral sin modificar la lógica de reproducción ni de datos.
struct ContentArea: View {
    let client: InnerTubeClient
    @ObservedObject var playback: PlaybackService
    @ObservedObject var library: LibraryModel
    @ObservedObject var history: PlayHistory
    @ObservedObject var libraryStore: LibraryStore
    @ObservedObject var playlistStore: UserPlaylistStore
    let selection: SidebarSection
    let searchState: SearchScreenState
    let lastQuery: String
    let onSearch: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if selection != .search {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(selection.title)
                        .font(.headline)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 20)
            }

            content
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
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
            RecentView(
                history: history,
                playback: playback,
                libraryStore: libraryStore
            )
        case .songs:
            LibrarySongsView(
                store: libraryStore,
                playback: playback,
                playlistStore: playlistStore
            )
        case .albums:
            LibraryAlbumsView(store: libraryStore)
        case .artists:
            LibraryArtistsView(store: libraryStore)
        case .store:
            StoreView()
        case .allPlaylists:
            PlaylistsView(store: playlistStore)
        case .search:
            SearchResultsView(
                state: searchState,
                lastQuery: lastQuery,
                playback: playback,
                libraryStore: libraryStore,
                onSearch: onSearch
            )
        }
    }
}
