import SwiftUI
import MusicphileCore

/// Celda de cuadrícula con carátula cuadrada de 8 pt, título y artista.
struct CoverCell: View {
    let title: String
    let subtitle: String
    let thumbnailURL: URL?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            CachedImage(
                url: thumbnailURL,
                size: 160,
                cornerRadius: 8
            )
            Text(title)
                .font(.headline)
                .lineLimit(1)
            Text(subtitle.isEmpty ? "—" : subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(width: 160, alignment: .leading)
        .contentShape(Rectangle())
    }
}

/// Avatar circular de artista. Si no hay miniatura, usa un círculo gris con
/// el icono `music.mic`.
struct ArtistAvatarView: View {
    let thumbnailURL: URL?
    let size: CGFloat

    var body: some View {
        ZStack {
            if thumbnailURL == nil {
                Circle()
                    .fill(Color.gray.opacity(0.25))
                Image(systemName: "music.mic")
                    .font(.system(size: max(16, size * 0.32)))
                    .foregroundStyle(.secondary)
            } else {
                CachedImage(
                    url: thumbnailURL,
                    size: size,
                    cornerRadius: size / 2
                )
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
    }
}

/// Cuadrícula adaptable con celdas mínimas de 160 pt.
struct AdaptiveCoverGrid<Item: Identifiable, Cell: View>: View {
    let items: [Item]
    private let cell: (Item) -> Cell
    private let columns = [GridItem(.adaptive(minimum: 160))]

    init(items: [Item], @ViewBuilder cell: @escaping (Item) -> Cell) {
        self.items = items
        self.cell = cell
    }

    var body: some View {
        LazyVGrid(columns: columns, alignment: .leading, spacing: 20) {
            ForEach(items) { item in
                cell(item)
            }
        }
    }
}
