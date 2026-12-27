import SwiftUI
import MusicphileCore

/// Resultados de búsqueda en el área central, con los cuatro filtros existentes.
struct SearchResultsView: View {
    let state: SearchScreenState
    @Binding var query: String
    @Binding var selectedFilter: SearchFilter
    let lastQuery: String
    let diagnosticText: String?
    let playback: PlaybackService
    let onSearch: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Spacer(minLength: 0)
                searchField
                Spacer(minLength: 0)
            }

            Picker("Filtro", selection: $selectedFilter) {
                Text("Todo").tag(SearchFilter.all)
                Text("Canciones").tag(SearchFilter.songs)
                Text("Álbumes").tag(SearchFilter.albums)
                Text("Playlists").tag(SearchFilter.playlists)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .glassSurface(cornerRadius: 8)
            .onChange(of: selectedFilter) { _, _ in onSearch() }

            if let diagnosticText {
                Text(diagnosticText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            searchContent
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)

            TextField("Buscar canciones, álbumes, playlists…", text: $query)
                .textFieldStyle(.plain)
                .font(.body)
                .onSubmit { onSearch() }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .frame(maxWidth: 520)
        .glassSurface(cornerRadius: 14)
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.15), lineWidth: 1)
        }
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var searchContent: some View {
        switch state {
        case .idle:
            StatusMessageView(info: "Escribe una búsqueda para empezar.")
                .frame(minHeight: 140)
        case .loading:
            StatusMessageView(loading: "Buscando…")
                .frame(minHeight: 140)
        case .loaded(let items):
            resultsList(items)
        case .empty(let query):
            StatusMessageView(
                error: .noResults(query: query),
                actionTitle: "Reintentar",
                action: onSearch
            )
            .frame(minHeight: 140)
        case .failed(let error):
            StatusMessageView(
                error: error,
                actionTitle: "Reintentar",
                action: onSearch
            )
            .frame(minHeight: 140)
        }
    }

    @ViewBuilder
    private func resultsList(_ items: [SearchItem]) -> some View {
        switch selectedFilter {
        case .all:
            let songs = items.filter { $0.kind == .song }
            let albums = items.filter { $0.kind == .album }
            let playlists = items.filter { $0.kind == .playlist }
            if songs.isEmpty && albums.isEmpty && playlists.isEmpty {
                StatusMessageView(info: "No encontramos resultados.")
                    .frame(minHeight: 140)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 22) {
                        if !songs.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Canciones")
                                    .font(.headline)
                                songsTable(songs)
                            }
                        }
                        if !albums.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("Álbumes")
                                    .font(.headline)
                                albumsGrid(albums)
                            }
                        }
                        if !playlists.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("Playlists")
                                    .font(.headline)
                                playlistsGrid(playlists)
                            }
                        }
                    }
                    .padding(.bottom, 12)
                }
            }
        case .songs, .albums, .playlists:
            let kind = itemKind(for: selectedFilter)
            let filtered = items.filter { $0.kind == kind }
            if filtered.isEmpty {
                StatusMessageView(info: emptyMessage(for: selectedFilter))
                    .frame(minHeight: 140)
            } else {
                ScrollView {
                    Group {
                        switch selectedFilter {
                        case .songs:
                            songsTable(filtered)
                        case .albums:
                            albumsGrid(filtered)
                        case .playlists:
                            playlistsGrid(filtered)
                        case .all:
                            EmptyView()
                        }
                    }
                    .padding(.bottom, 12)
                }
            }
        }
    }

    private func songsTable(_ songs: [SearchItem]) -> some View {
        let tracks = songs.map(\.track)
        return TrackTable(
            tracks: tracks,
            currentTrackID: playback.nowPlaying?.id,
            currentDuration: playback.duration,
            onPlay: { index, _ in
                guard tracks.indices.contains(index) else { return }
                Task { await playback.play(tracks, startingAt: index) }
            },
            onPlayNext: { playback.playNext($0) },
            onAddToQueue: { playback.addToQueue($0) }
        )
    }

    private func albumsGrid(_ albums: [SearchItem]) -> some View {
        AdaptiveCoverGrid(items: albums) { item in
            let cell = CoverCell(
                title: item.title,
                subtitle: item.artist,
                thumbnailURL: item.thumbnailURL
            )
            if let browseId = item.browseId {
                NavigationLink(value: browseId) {
                    cell
                }
                .buttonStyle(.plain)
            } else {
                cell
            }
        }
    }

    private func playlistsGrid(_ playlists: [SearchItem]) -> some View {
        AdaptiveCoverGrid(items: playlists) { item in
            let cell = CoverCell(
                title: item.title,
                subtitle: item.artist,
                thumbnailURL: item.thumbnailURL
            )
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

    private func itemKind(for filter: SearchFilter) -> SearchItemKind {
        switch filter {
        case .songs: return .song
        case .albums: return .album
        case .playlists: return .playlist
        case .all: return .song
        }
    }

    private func emptyMessage(for filter: SearchFilter) -> String {
        let quoted = "«\(lastQuery)»"
        switch filter {
        case .songs: return "No encontramos canciones para \(quoted)."
        case .albums: return "No encontramos álbumes para \(quoted)."
        case .playlists: return "No encontramos playlists para \(quoted)."
        case .all: return "No encontramos resultados para \(quoted)."
        }
    }
}
