import SwiftUI
import MusicphileCore

/// Biblioteca de canciones en tabla plana de 28 pt por fila.
struct LibrarySongsView: View {
    let library: LibraryModel
    let playback: PlaybackService

    var body: some View {
        if library.songs.isEmpty {
            if library.isLoadingCatalog {
                StatusMessageView(loading: "Cargando canciones…")
                    .frame(maxWidth: .infinity, minHeight: 140)
            } else {
                StatusMessageView(info: "Aún no hay canciones en la biblioteca.")
                    .frame(maxWidth: .infinity, minHeight: 140)
            }
        } else {
            let songs = library.songs
            let tracks = songs.map(\.track)
            ScrollView {
                TrackTable(
                    tracks: tracks,
                    albumTitleForTrack: { index, _ in
                        songs.indices.contains(index) ? songs[index].albumTitle : nil
                    },
                    currentTrackID: playback.nowPlaying?.id,
                    currentDuration: playback.duration,
                    onPlay: { index, _ in
                        guard tracks.indices.contains(index) else { return }
                        Task { await playback.play(tracks, startingAt: index) }
                    },
                    onPlayNext: { playback.playNext($0) },
                    onAddToQueue: { playback.addToQueue($0) }
                )
                .padding(.bottom, 12)
            }
        }
    }
}

/// Biblioteca de álbumes en cuadrícula adaptable.
struct LibraryAlbumsView: View {
    let library: LibraryModel

    var body: some View {
        if library.albums.isEmpty {
            if library.isLoadingCatalog {
                StatusMessageView(loading: "Cargando álbumes…")
                    .frame(maxWidth: .infinity, minHeight: 140)
            } else {
                StatusMessageView(info: "Aún no hay álbumes en la biblioteca.")
                    .frame(maxWidth: .infinity, minHeight: 140)
            }
        } else {
            ScrollView {
                AdaptiveCoverGrid(items: library.albums) { album in
                    let cell = CoverCell(
                        title: album.title,
                        subtitle: album.artist,
                        thumbnailURL: album.thumbnailURL
                    )
                    if let browseId = album.browseId {
                        NavigationLink(value: browseId) {
                            cell
                        }
                        .buttonStyle(.plain)
                    } else {
                        cell
                    }
                }
                .padding(.bottom, 12)
            }
        }
    }
}

/// Biblioteca de artistas en cuadrícula adaptable.
struct LibraryArtistsView: View {
    let library: LibraryModel

    var body: some View {
        if library.artists.isEmpty {
            if library.isLoadingCatalog {
                StatusMessageView(loading: "Cargando artistas…")
                    .frame(maxWidth: .infinity, minHeight: 140)
            } else {
                StatusMessageView(info: "Aún no hay artistas en la biblioteca.")
                    .frame(maxWidth: .infinity, minHeight: 140)
            }
        } else {
            ScrollView {
                AdaptiveCoverGrid(items: library.artists) { artist in
                    NavigationLink(value: ArtistRoute(
                        name: artist.name,
                        browseId: artist.browseId,
                        thumbnailURL: artist.thumbnailURL
                    )) {
                        CoverCell(
                            title: artist.name,
                            subtitle: "Artista",
                            thumbnailURL: artist.thumbnailURL
                        )
                    }
                    .buttonStyle(.plain)
                }
                .padding(.bottom, 12)
            }
        }
    }
}

/// Biblioteca de playlists en cuadrícula adaptable.
struct LibraryPlaylistsView: View {
    let library: LibraryModel

    var body: some View {
        if library.playlists.isEmpty {
            if library.isLoadingCatalog {
                StatusMessageView(loading: "Cargando playlists…")
                    .frame(maxWidth: .infinity, minHeight: 140)
            } else {
                StatusMessageView(info: "Aún no hay playlists en la biblioteca.")
                    .frame(maxWidth: .infinity, minHeight: 140)
            }
        } else {
            ScrollView {
                AdaptiveCoverGrid(items: library.playlists) { playlist in
                    let cell = CoverCell(
                        title: playlist.title,
                        subtitle: playlist.subtitle,
                        thumbnailURL: playlist.thumbnailURL
                    )
                    if let browseId = playlist.browseId {
                        NavigationLink(value: PlaylistRoute(browseId: browseId)) {
                            cell
                        }
                        .buttonStyle(.plain)
                    } else {
                        cell
                    }
                }
                .padding(.bottom, 12)
            }
        }
    }
}
