import SwiftUI
import MusicphileCore
import os

/// Pantalla de Inicio: cada sección de `home.json` en una fila horizontal de
/// carátulas. La carga se hace una sola vez al aparecer la vista.
struct HomeContentView: View {
    let client: InnerTubeClient
    @ObservedObject var library: LibraryModel
    @ObservedObject var playback: PlaybackService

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
                StatusMessageView(info: "No hay contenido disponible por ahora.")
                    .frame(maxWidth: .infinity, minHeight: 140)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 24) {
                        ForEach(Array(library.homeSections.enumerated()), id: \.offset) { _, section in
                            HomeSectionRow(section: section, playback: playback)
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 12)
                }
            }
        }
    }
}

/// Fila horizontal de una sección de inicio. Usa `HorizontalShelf` para el
/// desplazamiento con clic en los bordes.
private struct HomeSectionRow: View {
    let section: HomeSection
    @ObservedObject var playback: PlaybackService

    var body: some View {
        HorizontalShelf(
            title: section.title,
            items: section.items,
            onSeeAll: nil
        ) { item in
            homeItemCell(item)
        }
    }

    @ViewBuilder
    private func homeItemCell(_ item: CarouselItem) -> some View {
        let cell = CoverCell(
            title: item.title,
            subtitle: item.subtitle ?? "",
            thumbnailURL: item.thumbnailURL
        )

        switch item.type {
        case .track:
            // Solo navegable si tiene identificador (videoId o browseId).
            // Los mixes de "Mixes de canciones" no traen identificador
            // utilizable (ni browseId, ni playlistId, ni videoId) y se
            // muestran como celda sin acción.
            if !item.id.isEmpty {
                Button {
                    play(item)
                } label: {
                    cell
                }
                .buttonStyle(.plain)
            } else {
                cell
            }
        case .album:
            if let browseId = item.browseId,
               !browseId.isEmpty,
               browseId.hasPrefix("MPREb_") {
                NavigationLink(value: AlbumRoute(browseId: browseId)) {
                    cell
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else {
                cell
                    .contentShape(Rectangle())
                    .onAppear {
                        Logger(subsystem: "com.musicphile", category: "navigation")
                            .info("Álbum de Inicio sin browseId MPREb válido: \(item.title, privacy: .public)")
                    }
            }
        case .playlist:
            // Sólo se abre como detalle de playlist cuando trae un browseId
            // real de playlist (prefijo «VL»). Los mezclas/inicio de radio
            // desde Inicio sólo traen `watchEndpoint.playlistId` (p. ej.
            // «RDAMVM…», sin «VL»); abrir esas identificaciones como playlist
            // hace que `/browse` falle y se muestre «No encontramos datos».
            // Se dejan como celda sin navegación hasta que exista un flujo de
            // reproducción de mezclas (pendiente).
            if let browseId = item.browseId, browseId.hasPrefix("VL") {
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
