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
        let view = nsView as? TitlebarSeparatorView
        view?.configureWindow(nsView.window)
        // Reaplicar tras un ciclo de runloop para capturar la toolbar ya
        // construida por el sistema (el botón toggleSidebar y el separador
        // de título pueden no existir aún en viewWillMove/toWindow).
        Task { @MainActor [weak view] in
            await Task.yield()
            view?.configureWindow(view?.window)
        }
        // Segunda aplicación tras un breve retardo, una sola vez, sin timer
        // permanente, para cubrir el caso en que la toolbar se construye
        // de forma asíncrona por NavigationSplitView.
        Task { @MainActor [weak view] in
            try? await Task.sleep(nanoseconds: 250_000_000)
            view?.configureWindow(view?.window)
        }
    }
}
