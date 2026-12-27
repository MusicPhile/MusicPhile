import SwiftUI
import AppKit

/// Quita el separador de la barra de herramientas al adjuntarse a la ventana.
private final class TitlebarSeparatorView: NSView {
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        window?.titlebarSeparatorStyle = .none
    }
}

struct WindowTitlebarConfigurator: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        TitlebarSeparatorView()
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        nsView.window?.titlebarSeparatorStyle = .none
    }
}
