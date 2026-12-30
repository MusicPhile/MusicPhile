import SwiftUI
import MusicphileCore

/// Vista de «Todas las playlist»: playlists creadas por el usuario.
struct PlaylistsView: View {
    @ObservedObject var store: UserPlaylistStore

    @State private var isCreating = false
    @State private var draftName = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Spacer(minLength: 0)
                Button("Nueva playlist") {
                    draftName = ""
                    isCreating = true
                }
            }

            if isCreating {
                HStack(spacing: 8) {
                    TextField("Nombre de la playlist", text: $draftName)
                        .textFieldStyle(.roundedBorder)
                        .frame(maxWidth: 280)
                        .onSubmit {
                            createPlaylist()
                        }

                    Button("Crear") {
                        createPlaylist()
                    }
                    .disabled(draftName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    Button("Cancelar") {
                        draftName = ""
                        isCreating = false
                    }
                }
            }

            if store.playlists.isEmpty {
                StatusMessageView(info: "Todavía no tienes playlists.")
                    .frame(maxWidth: .infinity, minHeight: 140)
            } else {
                ScrollView {
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 160), spacing: 16)],
                        alignment: .leading,
                        spacing: 16
                    ) {
                        ForEach(store.playlists) { playlist in
                            playlistCell(playlist)
                        }
                    }
                    .padding(.bottom, 12)
                }
            }
        }
    }

    private func playlistCell(_ playlist: UserPlaylist) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if let coverURL = playlist.coverURL {
                CachedImage(
                    url: coverURL,
                    size: 160,
                    cornerRadius: 8
                )
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color.gray.opacity(0.25))
                    Image(systemName: "music.note.list")
                        .font(.system(size: 40))
                        .foregroundStyle(.secondary)
                }
                .frame(width: 160, height: 160)
            }

            Text(playlist.name)
                .font(.body)
                .lineLimit(1)
        }
        .frame(width: 160, alignment: .leading)
    }

    private func createPlaylist() {
        _ = store.createPlaylist(name: draftName)
        draftName = ""
        isCreating = false
    }
}
