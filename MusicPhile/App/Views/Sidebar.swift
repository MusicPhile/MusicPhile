import SwiftUI

enum SidebarSection: String, Hashable, Identifiable {
    case search
    case home
    case radio
    case recent
    case artists
    case albums
    case songs
    case store
    case allPlaylists

    var id: String { rawValue }

    var title: String {
        switch self {
        case .search: return "Buscar"
        case .home: return "Inicio"
        case .radio: return "Radio"
        case .recent: return "Recientes"
        case .artists: return "Artistas"
        case .albums: return "Álbumes"
        case .songs: return "Canciones"
        case .store: return "MusicPhile Store"
        case .allPlaylists: return "Todas las playlist"
        }
    }
}

/// Barra lateral plana con las secciones fijas y el pie de usuario.
struct Sidebar: View {
    @Binding var selection: SidebarSection?

    var body: some View {
        VStack(spacing: 0) {
            List(selection: $selection) {
                Section {
                    sidebarRow("Buscar", systemImage: "magnifyingglass", section: .search)
                    sidebarRow("Inicio", systemImage: "house", section: .home)
                    sidebarRow("Radio", systemImage: "dot.radiowaves.left.and.right", section: .radio)
                }

                Section("Biblioteca") {
                    sidebarRow("Recientes", systemImage: "clock", section: .recent)
                    sidebarRow("Artistas", systemImage: "music.mic", section: .artists)
                    sidebarRow("Álbumes", systemImage: "square.stack", section: .albums)
                    sidebarRow("Canciones", systemImage: "music.note", section: .songs)
                }

                Section("Tienda") {
                    sidebarRow("MusicPhile Store", systemImage: "bag", section: .store)
                }

                Section("Playlists") {
                    sidebarRow("Todas las playlist", systemImage: "music.note.list", section: .allPlaylists)
                }
            }
            .listStyle(.sidebar)
            .listRowSeparator(.hidden)
            .scrollContentBackground(.hidden)
            .contentMargins(.top, 0, for: .scrollContent)

            userFooter
        }
        .glassSurface(cornerRadius: 0)
        .navigationSplitViewColumnWidth(min: 220, ideal: 240, max: 280)
    }

    private func sidebarRow(_ title: String, systemImage: String, section: SidebarSection) -> some View {
        Label {
            Text(title)
                .font(.body)
        } icon: {
            Image(systemName: systemImage)
                .font(.system(size: 16))
        }
        .padding(.horizontal, 12)
        .tag(section)
    }

    private var userFooter: some View {
        // TODO: sustituir por el flujo de inicio de sesión con Google
        Button {
            openSettings()
        } label: {
            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(Color.secondary.opacity(0.25))
                    Image(systemName: "person.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                .frame(width: 28, height: 28)

                Text("Iniciar Sesión")
                    .font(.body)

                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .help("Abrir Ajustes")
    }

    private func openSettings() {
        if #available(macOS 13.0, *) {
            NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
        } else {
            NSApp.sendAction(Selector(("showPreferencesWindow:")), to: nil, from: nil)
        }
    }
}
