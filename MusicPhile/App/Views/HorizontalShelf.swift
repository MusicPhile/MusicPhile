import SwiftUI
import MusicphileCore

/// Fila horizontal desplazable con cabecera de sección y botones de
/// paginación en los bordes (solo visibles al pasar el ratón, como Apple Music).
///
/// - `title`: título de la sección.
/// - `onSeeAll`: acción opcional; cuando se pasa, se muestra un chevron `>`
///   en la cabecera que dispara la acción.
/// - `items`: colección de elementos a mostrar.
/// - `cell`: builder que genera la celda de cada elemento.
///
/// El desplazamiento entre páginas se hace con `ScrollViewReader` + `scrollTo`,
/// sin timers. Los botones de borde solo aparecen cuando hay contenido en esa
/// dirección.
struct HorizontalShelf<Item: Identifiable, Cell: View>: View {
    let title: String
    let items: [Item]
    let onSeeAll: (() -> Void)?
    @ViewBuilder let cell: (Item) -> Cell

    @State private var hover = false
    @State private var viewportWidth: CGFloat = 0
    @State private var pageIndex = 0

    private let spacing: CGFloat = 16
    /// Ancho estimado de cada celda para calcular cuántas caben en una página.
    private let estimatedItemWidth: CGFloat = 160

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            shelfHeader

            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: spacing) {
                        ForEach(items) { item in
                            cell(item)
                                .id(item.id)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .background(
                    GeometryReader { geo in
                        Color.clear
                            .preference(key: ViewportWidthKey.self, value: geo.size.width)
                    }
                )
                .onPreferenceChange(ViewportWidthKey.self) { viewportWidth = $0 }
                .overlay(alignment: .leading) {
                    if hover && canGoBackward {
                        navigateButton(direction: .backward, proxy: proxy)
                    }
                }
                .overlay(alignment: .trailing) {
                    if hover && canGoForward {
                        navigateButton(direction: .forward, proxy: proxy)
                    }
                }
            }
        }
        .onHover { hover = $0 }
    }

    // MARK: - Cabecera

    @ViewBuilder
    private var shelfHeader: some View {
        if let onSeeAll {
            Button {
                onSeeAll()
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(title)
                        .font(.title2)
                    Image(systemName: "chevron.right")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)
            .contentShape(Rectangle())
        } else {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(title)
                    .font(.title2)
                Spacer(minLength: 0)
            }
        }
    }

    // MARK: - Navegación por páginas

    private var itemsPerPage: Int {
        guard viewportWidth > 0 else { return 1 }
        let step = estimatedItemWidth + spacing
        return max(1, Int((viewportWidth + spacing) / step))
    }

    private var maxPage: Int {
        max(0, items.count - itemsPerPage)
    }

    private var canGoBackward: Bool {
        pageIndex > 0
    }

    private var canGoForward: Bool {
        pageIndex < maxPage
    }

    @ViewBuilder
    private func navigateButton(direction: NavigationDirection, proxy: ScrollViewProxy) -> some View {
        let can = direction == .backward ? canGoBackward : canGoForward
        Button {
            guard can else { return }
            withAnimation(.easeOut(duration: 0.2)) {
                if direction == .backward {
                    pageIndex = max(0, pageIndex - 1)
                } else {
                    pageIndex = min(maxPage, pageIndex + 1)
                }
                if items.indices.contains(pageIndex) {
                    proxy.scrollTo(items[pageIndex].id, anchor: .leading)
                }
            }
        } label: {
            Image(systemName: direction == .backward ? "chevron.left" : "chevron.right")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Color.primary)
                .frame(width: 32, height: 32)
                .background(Color.secondary.opacity(0.15), in: Circle())
        }
        .buttonStyle(.plain)
        .disabled(!can)
        .opacity(can ? 1 : 0)
    }
}

/// Dirección de desplazamiento de los botones de borde.
private enum NavigationDirection {
    case backward
    case forward
}

/// Clave de preferencia para leer el ancho del viewport del scroll.
private struct ViewportWidthKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}
