import SwiftUI
import MusicphileCore

/// Mensaje de estado reutilizable para carga, errores y estados informativos.
struct StatusMessageView: View {
    private enum Content {
        case loading(String)
        case error(MusicphileError)
        case info(String)
    }

    private let content: Content
    private let prefix: String
    private let actionTitle: String?
    private let action: (() -> Void)?

    init(
        error: MusicphileError,
        prefix: String = "",
        actionTitle: String? = "Reintentar",
        action: (() -> Void)? = nil
    ) {
        self.content = .error(error)
        self.prefix = prefix
        self.actionTitle = actionTitle
        self.action = action
    }

    init(loading message: String = "Cargando…") {
        self.content = .loading(message)
        self.prefix = ""
        self.actionTitle = nil
        self.action = nil
    }

    init(info message: String, actionTitle: String? = nil, action: (() -> Void)? = nil) {
        self.content = .info(message)
        self.prefix = ""
        self.actionTitle = actionTitle
        self.action = action
    }

    var body: some View {
        VStack(spacing: 8) {
            switch content {
            case .loading(let message):
                ProgressView()
                    .controlSize(.small)
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            case .error(let error):
                Image(systemName: "exclamationmark.triangle")
                    .foregroundStyle(.red)
                Text("\(prefix)\(error.userMessage)")
                    .font(.callout)
                    .multilineTextAlignment(.center)
            case .info(let message):
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .controlSize(.small)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 80)
        .padding(.vertical, 8)
    }
}
