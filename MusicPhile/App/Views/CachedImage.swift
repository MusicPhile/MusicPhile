import SwiftUI
import MusicphileCore

/// Miniatura que delega la carga y la caché en `ImageLoader`.
struct CachedImage: View {
    let url: URL?
    let size: CGFloat
    let cornerRadius: CGFloat

    @State private var image: CGImage?
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        ZStack {
            if let image {
                Image(decorative: image, scale: displayScale)
                    .resizable()
                    .scaledToFill()
            } else {
                Color.gray.opacity(0.2)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
        .task(id: url) {
            image = nil
            guard let url else { return }
            let maxPixel = Self.maxPixel(for: size, scale: displayScale)
            let loaded = await ImageLoader.shared.image(for: url, maxPixel: maxPixel)
            guard !Task.isCancelled else { return }
            image = loaded
        }
    }

    /// Decodifica al tamaño realmente mostrado en pantalla, con tope de 160 px
    /// para miniaturas y 600 px para portadas grandes.
    static func maxPixel(for size: CGFloat, scale: CGFloat) -> Int {
        let requested = max(1, Int((size * scale).rounded(.up)))
        let cap = size <= 160 ? 160 : 600
        return min(requested, cap)
    }
}
