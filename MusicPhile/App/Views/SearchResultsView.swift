import SwiftUI
import MusicphileCore
import os

/// Resultados de búsqueda en el área central, siempre sin filtros y en el
/// orden fijo: Top resultados, Artistas, Álbumes, Canciones y Playlists.
struct SearchResultsView: View {
    let state: SearchScreenState
    let lastQuery: String
    @ObservedObject var playback: PlaybackService
    @ObservedObject var libraryStore: LibraryStore
    let onSearch: () -> Void

    var body: some View {
        switch state {
        case .idle:
            StatusMessageView(info: "Escribe una búsqueda para empezar.")
                .frame(minHeight: 140)
        case .loading:
            StatusMessageView(loading: "Buscando…")
                .frame(minHeight: 140)
        case .loaded(let items):
            loadedContent(items)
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
    private func loadedContent(_ items: [SearchItem]) -> some View {
        if items.isEmpty {
            StatusMessageView(info: "No encontramos resultados para «\(lastQuery)».")
                .frame(minHeight: 140)
        } else {
            let likedTrackIDs = Set(libraryStore.likedSongs.map(\.id))
            let songs = items.filter { $0.kind == .song }
            let artists = items.filter { $0.kind == .artist }
            let albums = items.filter { $0.kind == .album }
            let playlists = items.filter { $0.kind == .playlist }

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 26) {
                    topResultsSection(Array(items.prefix(8)), songs: songs)
                    if !artists.isEmpty {
                        artistsSection(artists)
                    }
                    if !albums.isEmpty {
                        albumsSection(albums)
                    }
                    if !songs.isEmpty {
                        songsSection(songs, likedTrackIDs: likedTrackIDs)
                    }
                    if !playlists.isEmpty {
                        playlistsSection(playlists)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 16)
            }
        }
    }

    // MARK: - Top resultados

    private var topColumns: [GridItem] {
        Array(repeating: GridItem(.flexible(minimum: 0), spacing: 12), count: 4)
    }

    private func topResultsSection(_ items: [SearchItem], songs: [SearchItem]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader("Top resultados")
            LazyVGrid(columns: topColumns, alignment: .leading, spacing: 12) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    topResultCard(item, allSongs: songs)
                }
            }
        }
    }

    /// Etiqueta de la tarjeta de un resultado destacado (título, subtítulo y
    /// carátula). Se reconstruye en cada rama para poder reusarla.
    @ViewBuilder
    private func topResultLabel(_ item: SearchItem) -> some View {
        HStack(spacing: 10) {
            CachedImage(
                url: item.thumbnailURL,
                size: 56,
                cornerRadius: 6
            )

            VStack(alignment: .leading, spacing: 3) {
                Text(item.title)
                    .font(.headline)
                    .lineLimit(1)
                Text(topResultSubtitle(for: item))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, minHeight: 70, maxHeight: 70, alignment: .leading)
        .background(
            Color.secondary.opacity(0.12),
            in: RoundedRectangle(cornerRadius: 8)
        )
        .contentShape(RoundedRectangle(cornerRadius: 8))
    }

    /// Tarjeta de resultado destacado. Cada tipo responde al pulsarse:
    /// canción reproduce (cola = canciones de la búsqueda), álbum/artista y
    /// playlist navegan a su detalle cuando tienen identificador válido.
    @ViewBuilder
    private func topResultCard(_ item: SearchItem, allSongs: [SearchItem]) -> some View {
        switch item.kind {
        case .song:
            Button {
                playSong(item, in: allSongs)
            } label: {
                topResultLabel(item)
            }
            .buttonStyle(.plain)
        case .album:
            if let browseId = item.browseId,
               !browseId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
               browseId.hasPrefix("MPREb_") {
                NavigationLink(value: AlbumRoute(browseId: browseId)) {
                    topResultLabel(item)
                }
                .buttonStyle(.plain)
            } else {
                topResultLabel(item)
            }
        case .artist:
            if let browseId = item.browseId {
                NavigationLink(
                    value: ArtistRoute(
                        name: item.title,
                        browseId: browseId,
                        thumbnailURL: item.thumbnailURL
                    )
                ) {
                    topResultLabel(item)
                }
                .buttonStyle(.plain)
            } else {
                topResultLabel(item)
            }
        case .playlist:
            if let browseId = item.browseId {
                NavigationLink(value: PlaylistRoute(browseId: browseId)) {
                    topResultLabel(item)
                }
                .buttonStyle(.plain)
            } else {
                topResultLabel(item)
            }
        }
    }

    private func playSong(_ item: SearchItem, in allSongs: [SearchItem]) {
        let songItems = allSongs.filter { $0.kind == .song }
        let tracks = songItems.map(\.track)
        guard let index = songItems.firstIndex(where: { $0.id == item.id }) else { return }
        Task { await playback.play(tracks, startingAt: index) }
    }

    private func topResultSubtitle(for item: SearchItem) -> String {
        switch item.kind {
        case .artist:
            return "Artista"
        case .song:
            return item.artist.isEmpty ? "Canción" : "Canción · \(item.artist)"
        case .album:
            return item.artist.isEmpty ? "Álbum" : "Álbum · \(item.artist)"
        case .playlist:
            return item.artist.isEmpty ? "Playlist" : "Playlist · \(item.artist)"
        }
    }

    // MARK: - Artistas

    private func artistsSection(_ artists: [SearchItem]) -> some View {
        HorizontalShelf(
            title: "Artistas",
            items: artists,
            onSeeAll: nil
        ) { artist in
            if let browseId = artist.browseId {
                NavigationLink(value: ArtistRoute(
                    name: artist.title,
                    browseId: browseId,
                    thumbnailURL: artist.thumbnailURL
                )) {
                    artistCard(artist)
                }
                .buttonStyle(.plain)
                .contentShape(Rectangle())
            } else {
                artistCard(artist)
            }
        }
    }

    private func artistCard(_ artist: SearchItem) -> some View {
        VStack(spacing: 8) {
            ArtistAvatarView(
                thumbnailURL: artist.thumbnailURL,
                size: 120
            )
            Text(artist.title)
                .font(.body)
                .lineLimit(1)
                .multilineTextAlignment(.center)
                .frame(width: 120)
        }
        .frame(width: 120)
    }

    // MARK: - Álbumes y playlists

    private func albumsSection(_ albums: [SearchItem]) -> some View {
        HorizontalShelf(
            title: "Álbumes",
            items: albums,
            onSeeAll: nil
        ) { album in
            if let browseId = album.browseId,
               !browseId.isEmpty,
               browseId.hasPrefix("MPREb_") {
                NavigationLink(value: AlbumRoute(browseId: browseId)) {
                    mediaCard(title: album.title, subtitle: album.artist, thumbnailURL: album.thumbnailURL)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else {
                mediaCard(title: album.title, subtitle: album.artist, thumbnailURL: album.thumbnailURL)
                    .contentShape(Rectangle())
                    .onAppear {
                        Logger(subsystem: "com.musicphile", category: "navigation")
                            .info("Álbum de búsqueda sin browseId MPREb válido: \(album.title, privacy: .public)")
                    }
            }
        }
    }

    private func playlistsSection(_ playlists: [SearchItem]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader("Playlists")
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 160), spacing: 16)],
                alignment: .leading,
                spacing: 16
            ) {
                ForEach(Array(playlists.enumerated()), id: \.offset) { _, playlist in
                    if let browseId = playlist.browseId, !browseId.isEmpty {
                        NavigationLink(value: PlaylistRoute(browseId: browseId)) {
                            mediaCard(
                                title: playlist.title,
                                subtitle: playlist.artist,
                                thumbnailURL: playlist.thumbnailURL
                            )
                        }
                        .buttonStyle(.plain)
                    } else {
                        mediaCard(
                            title: playlist.title,
                            subtitle: playlist.artist,
                            thumbnailURL: playlist.thumbnailURL
                        )
                    }
                }
            }
        }
    }

    private func mediaCard(title: String, subtitle: String, thumbnailURL: URL?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            CachedImage(
                url: thumbnailURL,
                size: 160,
                cornerRadius: 8
            )
            Text(title)
                .font(.body)
                .lineLimit(1)
            Text(subtitle.isEmpty ? "—" : subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(width: 160, alignment: .leading)
        .contentShape(Rectangle())
    }

    // MARK: - Canciones

    private func songsSection(_ songs: [SearchItem], likedTrackIDs: Set<String>) -> some View {
        let visibleSongs = Array(songs.prefix(5).enumerated())
        let tracks = songs.map(\.track)
        return VStack(alignment: .leading, spacing: 8) {
            sectionHeader("Canciones")
            VStack(spacing: 0) {
                ForEach(visibleSongs, id: \.offset) { index, song in
                    songRow(
                        song,
                        index: index,
                        tracks: tracks,
                        likedTrackIDs: likedTrackIDs
                    )
                    if index < visibleSongs.count - 1 {
                        Divider()
                            .padding(.leading, 50)
                    }
                }
            }
            if songs.count > 5 {
                Button("Ver todas") {
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.accentColor)
            }
        }
    }

    private func songRow(
        _ song: SearchItem,
        index: Int,
        tracks: [Track],
        likedTrackIDs: Set<String>
    ) -> some View {
        HStack(spacing: 10) {
            CachedImage(
                url: song.thumbnailURL,
                size: 40,
                cornerRadius: 6
            )

            VStack(alignment: .leading, spacing: 2) {
                Text(song.title)
                    .font(.body)
                    .lineLimit(1)
                Text(song.artist.isEmpty ? "—" : song.artist)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 0)

            Button {
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 15))
                    .foregroundStyle(.secondary)
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Opciones")
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .highPriorityGesture(
            TapGesture(count: 2).onEnded {
                guard tracks.indices.contains(index) else { return }
                Task { await playback.play(tracks, startingAt: index) }
            }
        )
        .contextMenu {
            let isLiked = likedTrackIDs.contains(song.id)
            Button(isLiked ? "Quitar me gusta" : "Me gusta") {
                libraryStore.toggleLike(song.track)
            }
            // TODO: añadir pistas a playlist
            Button("Añadir a playlist") {}
                .disabled(true)
        }
        .help("Doble clic para reproducir")
    }

    // MARK: - Cabecera de sección

    private func sectionHeader(_ title: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(title)
                .font(.title2)
            Image(systemName: "chevron.right")
                .font(.title3)
                .foregroundStyle(.secondary)
            Spacer(minLength: 0)
        }
    }
}
