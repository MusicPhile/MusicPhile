import AppKit
import MusicphileCore
import SwiftUI

/// Ventana de Ajustes de la aplicación.
struct SettingsView: View {
    @AppStorage("playbackVolume") private var playbackVolume: Double = 0.7
    @AppStorage("notifyTrackStart") private var notifyTrackStart: Bool = true
    @State private var cacheCleared = false

    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"
    }

    var body: some View {
        formContent
            .frame(width: 460)
            .padding(20)
    }

    @ViewBuilder
    private var formContent: some View {
        if #available(macOS 13.0, *) {
            rawForm
                .formStyle(.grouped)
        } else {
            rawForm
        }
    }

    private var rawForm: some View {
        Form {
            Section("Reproducción") {
                LabeledContentCompat(title: "Calidad preferida", value: "Automática (audio/mp4)")
                Toggle(
                    "Restaurar el volumen al arrancar",
                    isOn: Binding(
                        get: { playbackVolume >= 0 },
                        set: { _ in }
                    )
                )
            }

            Section("Notificaciones") {
                Toggle("Notificar la canción actual", isOn: $notifyTrackStart)
                Button("Abrir Ajustes del Sistema") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.notifications") {
                        NSWorkspace.shared.open(url)
                    }
                }
            }

            Section("Caché") {
                HStack {
                    Button("Borrar caché de imágenes") {
                        Task {
                            await ImageCache.shared.removeAllMemory()
                            cacheCleared = true
                        }
                    }
                    if cacheCleared {
                        Text("Borrada")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Section("Keyboard shortcuts") {
                LabeledContentCompat(title: "Play / Pause", value: "Space")
                LabeledContentCompat(title: "Next track", value: "⌘ →")
                LabeledContentCompat(title: "Previous track", value: "⌘ ←")
                LabeledContentCompat(title: "Focus search", value: "⌘ F")
            }

            Section("Acerca de") {
                LabeledContentCompat(title: "Versión", value: appVersion)
                if let repoURL = URL(string: "https://github.com") {
                    Link("Repositorio", destination: repoURL)
                }
                if let licenseURL = URL(string: "https://www.gnu.org/licenses/gpl-3.0.html") {
                    Link("Licencia GPL-3.0", destination: licenseURL)
                }
            }
        }
    }
}

private struct LabeledContentCompat: View {
    let title: String
    let value: String

    var body: some View {
        HStack {
            Text(title)
            Spacer(minLength: 12)
            Text(value)
                .foregroundStyle(.secondary)
        }
    }
}
