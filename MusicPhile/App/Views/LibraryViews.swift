import SwiftUI
import MusicphileCore
import os

/// Biblioteca de canciones marcadas con «Me gusta».
struct LibrarySongsView: View {
    @ObservedObject var store: LibraryStore
    @ObservedObject var playback: PlaybackService
    @ObservedObject var playlistStore: UserPlaylistStore

    var body: some View {
        let liked = store.likedSongs
        if liked.isEmpty {
            StatusMessageView(info: "Todavía no te gusta ninguna canción.")
                .frame(maxWidth: .infinity, minHeight: 140)
        } else {
            let tracks = liked.map(\.track)
            let likedTrackIDs = Set(liked.map(\.id))
            ScrollView {
                TrackTable(
                    tracks: tracks,
                    albumTitleForTrack: { index, _ in
                        liked.indices.contains(index) ? liked[index].albumTitle : nil
                    },
                    currentTrackID: playback.nowPlaying?.id,
                    currentDuration: playback.duration,
                    onPlay: { index, _ in
                        guard tracks.indices.contains(index) else { return }
                        Task { await playback.play(tracks, startingAt: index) }
                    },
                    onPlayNext: { playback.playNext($0) },
                    onAddToQueue: { playback.addToQueue($0) },
                    likedTrackIDs: likedTrackIDs,
                    onToggleLike: { track in
                        store.toggleLike(track)
                    },
                    playlistStore: playlistStore
                )
                .padding(.bottom, 12)
            }
        }
    }
}

/// Biblioteca de álbumes guardados.
struct LibraryAlbumsView: View {
    @ObservedObject var store: LibraryStore
    var onSearchAlbum: ((String) -> Void)? = nil

    var body: some View {
        let albums = store.savedAlbums
        if albums.isEmpty {
            StatusMessageView(info: "Todavía no tienes álbumes guardados.")
                .frame(maxWidth: .infinity, minHeight: 140)
        } else {
            ScrollView {
                AdaptiveCoverGrid(items: albums) { album in
                    let cell = CoverCell(
                        title: album.title,
                        subtitle: album.artist,
                        thumbnailURL: album.thumbnailURL
                    )
                    if let browseId = album.browseId,
                       !browseId.isEmpty,
                       browseId.hasPrefix("MPREb_") {
                        NavigationLink(value: AlbumRoute(browseId: browseId)) {
                            cell
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    } else {
                        VStack(alignment: .leading, spacing: 6) {
                            cell
                            if let onSearchAlbum {
                                Button("Open in search") {
                                    let query = album.artist.isEmpty
                                        ? album.title
                                        : "\(album.title) \(album.artist)"
                                    onSearchAlbum(query)
                                }
                                .buttonStyle(.link)
                                .font(.caption)
                            }
                        }
                        .contentShape(Rectangle())
                        .onAppear {
                            Logger(subsystem: "com.musicphile", category: "navigation")
                                .info("Álbum de Biblioteca sin browseId MPREb válido: \(album.title, privacy: .public)")
                        }
                    }
                }
                .padding(.bottom, 12)
            }
        }
    }
}

/// Biblioteca de artistas seguidos en cuadrícula de avatares circulares.
struct LibraryArtistsView: View {
    @ObservedObject var store: LibraryStore
    private let columns = [GridItem(.adaptive(minimum: 120), alignment: .top)]

    var body: some View {
        let artists = store.followedArtists
        if artists.isEmpty {
            StatusMessageView(info: "Todavía no sigues a ningún artista.")
                .frame(maxWidth: .infinity, minHeight: 140)
        } else {
            ScrollView {
                LazyVGrid(columns: columns, alignment: .leading, spacing: 20) {
                    ForEach(artists) { artist in
                        NavigationLink(value: ArtistRoute(
                            name: artist.name,
                            browseId: artist.browseId,
                            thumbnailURL: artist.thumbnailURL
                        )) {
                            VStack(spacing: 8) {
                                ArtistAvatarView(
                                    thumbnailURL: artist.thumbnailURL,
                                    size: 120
                                )
                                Text(artist.name)
                                    .font(.body)
                                    .lineLimit(1)
                                    .multilineTextAlignment(.center)
                                    .frame(width: 120)
                            }
                            .frame(width: 120)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.bottom, 12)
            }
        }
    }
}
