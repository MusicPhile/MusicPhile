import SwiftUI

enum SidebarSection: String, Hashable, Identifiable {
    case songs
    case albums
    case artists
    case playlists
    case home
    case search
    case queue

    var id: String { rawValue }

    var title: String {
        switch self {
        case .songs: return "Canciones"
        case .albums: return "Álbumes"
        case .artists: return "Artistas"
        case .playlists: return "Playlists"
        case .home: return "Inicio"
        case .search: return "Buscar"
        case .queue: return "Cola"
        }
    }
}

/// Barra lateral plana con secciones de Biblioteca, Explorar y Cola.
/// La selección usa el color de acento del sistema que aplica `.sidebar`.
struct Sidebar: View {
    @Binding var selection: SidebarSection?
    let queueCount: Int
    let nowPlayingTitle: String?

    var body: some View {
        List(selection: $selection) {
            Section("Biblioteca") {
                Label("Canciones", systemImage: "music.note")
                    .tag(SidebarSection.songs)
                Label("Álbumes", systemImage: "square.stack")
                    .tag(SidebarSection.albums)
                Label("Artistas", systemImage: "music.mic")
                    .tag(SidebarSection.artists)
                Label("Playlists", systemImage: "music.note.list")
                    .tag(SidebarSection.playlists)
            }

            Section("Explorar") {
                Label("Inicio", systemImage: "house")
                    .tag(SidebarSection.home)
                Label("Buscar", systemImage: "magnifyingglass")
                    .tag(SidebarSection.search)
            }

            Section("Cola") {
                HStack(spacing: 8) {
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Cola")
                            if let nowPlayingTitle {
                                Text(nowPlayingTitle)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                    } icon: {
                        Image(systemName: "list.number")
                    }

                    Spacer(minLength: 4)

                    Text("\(queueCount)")
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                .tag(SidebarSection.queue)
            }
        }
        .listStyle(.sidebar)
        .scrollContentBackground(.hidden)
        .glassSurface(cornerRadius: 0)
        .navigationSplitViewColumnWidth(min: 190, ideal: 220, max: 280)
    }
}
