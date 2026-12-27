import SwiftUI
import MusicphileCore

/// Pantalla de Inicio: cada sección de `home.json` en una fila horizontal de
/// carátulas. La carga se hace una sola vez al aparecer la vista.
struct HomeContentView: View {
    let client: InnerTubeClient
    let library: LibraryModel
    let playback: PlaybackService

    var body: some View {
        switch library.homeState {
        case .idle, .loading:
            StatusMessageView(loading: "Cargando inicio…")
                .frame(maxWidth: .infinity, minHeight: 140)
        case .failed(let error):
            StatusMessageView(
                error: error,
                actionTitle: "Reintentar",
                action: { Task { await library.reloadHome(client: client) } }
            )
            .frame(maxWidth: .infinity, minHeight: 140)
        case .loaded:
            if library.homeSections.isEmpty {
                StatusMessageView(info: "No hay secciones para mostrar.")
                    .frame(maxWidth: .infinity, minHeight: 140)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 24) {
                        ForEach(Array(library.homeSections.enumerated()), id: \.offset) { _, section in
                            HomeSectionRow(section: section, playback: playback)
                        }
                    }
                    .padding(.bottom, 12)
                }
            }
        }
    }
}

private struct HomeSectionRow: View {
    let section: HomeSection
    let playback: PlaybackService

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(section.title)
                .font(.headline)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 16) {
                    ForEach(Array(section.items.enumerated()), id: \.offset) { _, item in
                        itemView(item)
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }

    @ViewBuilder
    private func itemView(_ item: CarouselItem) -> some View {
        let cell = CoverCell(
            title: item.title,
            subtitle: item.subtitle ?? "",
            thumbnailURL: item.thumbnailURL
        )

        switch item.type {
        case .track:
            Button {
                play(item)
            } label: {
                cell
            }
            .buttonStyle(.plain)
        case .album:
            if let browseId = item.browseId {
                NavigationLink(value: AlbumRoute(browseId: browseId)) {
                    cell
                }
                .buttonStyle(.plain)
            } else {
                cell
            }
        case .playlist:
            if let browseId = item.browseId {
                NavigationLink(value: PlaylistRoute(browseId: browseId)) {
                    cell
                }
                .buttonStyle(.plain)
            } else {
                cell
            }
        }
    }

    private func play(_ item: CarouselItem) {
        let tracks = section.items
            .filter { $0.type == .track && !$0.id.isEmpty }
            .map { Track(id: $0.id, title: $0.title, artist: $0.subtitle ?? "", thumbnailURL: $0.thumbnailURL) }
        guard let index = tracks.firstIndex(where: { $0.id == item.id }) else { return }
        Task { await playback.play(tracks, startingAt: index) }
    }
}
