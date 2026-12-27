import SwiftUI
import AppKit

/// Quita el separador de la barra de herramientas y oculta el botón de
/// alternar la barra lateral al adjuntarse a la ventana.
private final class TitlebarSeparatorView: NSView {
    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        configureWindow(newWindow)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        configureWindow(window)
        Task { @MainActor [weak self] in
            await Task.yield()
            guard let self else { return }
            self.configureWindow(self.window)
        }
    }

    func configureWindow(_ target: NSWindow?) {
        guard let target else { return }
        target.titlebarSeparatorStyle = .none
        for item in target.toolbar?.items ?? []
        where item.itemIdentifier == .toggleSidebar {
            item.isHidden = true
        }
    }
}

struct WindowTitlebarConfigurator: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        TitlebarSeparatorView()
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        (nsView as? TitlebarSeparatorView)?.configureWindow(nsView.window)
    }
}
