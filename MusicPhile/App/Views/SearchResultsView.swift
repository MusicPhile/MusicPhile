import SwiftUI
import MusicphileCore

/// Resultados de búsqueda en el área central, siempre sin filtros y en el
/// orden fijo: Top resultados, Artistas, Álbumes, Canciones y Playlists.
struct SearchResultsView: View {
    let state: SearchScreenState
    let lastQuery: String
    let playback: PlaybackService
    let libraryStore: LibraryStore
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
                    topResultsSection(Array(items.prefix(8)))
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
                .padding(.bottom, 16)
            }
        }
    }

    // MARK: - Top resultados

    private var topColumns: [GridItem] {
        Array(repeating: GridItem(.flexible(minimum: 0), spacing: 12), count: 4)
    }

    private func topResultsSection(_ items: [SearchItem]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader("Top resultados")
            LazyVGrid(columns: topColumns, alignment: .leading, spacing: 12) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    topResultCard(item)
                }
            }
        }
    }

    private func topResultCard(_ item: SearchItem) -> some View {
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
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader("Artistas")
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 16) {
                    ForEach(Array(artists.enumerated()), id: \.offset) { _, artist in
                        if let browseId = artist.browseId {
                            NavigationLink(value: ArtistRoute(
                                name: artist.title,
                                browseId: browseId,
                                thumbnailURL: artist.thumbnailURL
                            )) {
                                artistCard(artist)
                            }
                            .buttonStyle(.plain)
                        } else {
                            artistCard(artist)
                        }
                    }
                }
                .padding(.vertical, 2)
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
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader("Álbumes")
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 16) {
                    ForEach(Array(albums.enumerated()), id: \.offset) { _, album in
                        if let browseId = album.browseId {
                            NavigationLink(value: AlbumRoute(browseId: browseId)) {
                                mediaCard(
                                    title: album.title,
                                    subtitle: album.artist,
                                    thumbnailURL: album.thumbnailURL
                                )
                            }
                            .buttonStyle(.plain)
                        } else {
                            mediaCard(
                                title: album.title,
                                subtitle: album.artist,
                                thumbnailURL: album.thumbnailURL
                            )
                        }
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }

    private func playlistsSection(_ playlists: [SearchItem]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader("Playlists")
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 16) {
                    ForEach(Array(playlists.enumerated()), id: \.offset) { _, playlist in
                        if let browseId = playlist.browseId {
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
                .padding(.vertical, 2)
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
