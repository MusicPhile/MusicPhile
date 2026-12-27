import SwiftUI

/// Único punto de la interfaz que decide entre Liquid Glass (macOS 26) y su
/// respaldo con material en versiones anteriores. Las vistas nunca llaman a
/// `glassEffect` ni a `GlassEffectContainer` directamente.
struct GlassSurfaceModifier: ViewModifier {
    let cornerRadius: CGFloat

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            content.glassEffect(
                .regular,
                in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            )
        } else {
            content.background(
                .regularMaterial,
                in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            )
        }
    }
}

extension View {
    /// Aplica vidrio líquido en macOS 26 o material regular en macOS 14–15.
    func glassSurface(cornerRadius: CGFloat = 16) -> some View {
        modifier(GlassSurfaceModifier(cornerRadius: cornerRadius))
    }
}

/// Agrupa efectos de vidrio cercanos para que SwiftUI los una en una sola
/// superficie en lugar de crear uno por botón.
struct GlassGroup<Content: View>: View {
    let spacing: CGFloat?
    private let content: Content

    init(spacing: CGFloat? = nil, @ViewBuilder content: () -> Content) {
        self.spacing = spacing
        self.content = content()
    }

    @ViewBuilder
    var body: some View {
        if #available(macOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) { content }
        } else {
            content
        }
    }
}
