import AppKit
import Combine
import SwiftUI
import UserNotifications

/// Estado observable de la app compartido por los flujos de permisos.
@MainActor
final class AppState: ObservableObject {
    static let shared = AppState()

    private static let hasSeenWelcomeKey = "hasSeenWelcome"

    @Published private(set) var notificationsAuthorized = false

    private init() {}

    /// Actualiza el estado de autorización y decide si debe mostrarse la bienvenida.
    func shouldPresentWelcome() async -> Bool {
        let status = await notificationAuthorizationStatus()
        notificationsAuthorized = status == .authorized || status == .provisional

        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: Self.hasSeenWelcomeKey) else { return false }
        guard status == .notDetermined else {
            defaults.set(true, forKey: Self.hasSeenWelcomeKey)
            return false
        }
        return true
    }

    func requestNotificationAuthorization() async {
        let granted = await requestAuthorization(options: [.alert, .sound])
        notificationsAuthorized = granted
    }

    func markWelcomeSeen() {
        UserDefaults.standard.set(true, forKey: Self.hasSeenWelcomeKey)
    }
}

/// Hoja de primer inicio: bienvenida y solicitud de permiso de notificaciones.
struct WelcomeView: View {
    private enum Step {
        case welcome
        case notifications
    }

    @ObservedObject var appState: AppState

    @Environment(\.dismiss) private var dismiss
    @State private var step: Step = .welcome
    @State private var isRequestingAuthorization = false

    var body: some View {
        VStack(spacing: 20) {
            switch step {
            case .welcome:
                welcomeStep
            case .notifications:
                notificationsStep
            }
        }
        .padding(32)
        .frame(width: 420)
    }

    @ViewBuilder
    private var welcomeStep: some View {
        if let appIcon = NSApp.applicationIconImage {
            Image(nsImage: appIcon)
                .resizable()
                .interpolation(.high)
                .frame(width: 96, height: 96)
        }

        Text("Bienvenido a MusicPhile")
            .font(.largeTitle)
            .fontWeight(.bold)
            .multilineTextAlignment(.center)

        Text("Escucha tu música de YouTube Music con una app nativa, ligera y pensada para el Mac.")
            .font(.body)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .lineLimit(2)
            .fixedSize(horizontal: false, vertical: true)

        Button {
            step = .notifications
        } label: {
            Text("Comenzar a escuchar")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private var notificationsStep: some View {
        Image(systemName: "bell.badge")
            .font(.system(size: 48))
            .foregroundStyle(.tint)

        Text("Notificaciones de canciones")
            .font(.title2)
            .fontWeight(.semibold)
            .multilineTextAlignment(.center)

        Text("MusicPhile puede mostrar una notificación al empezar cada canción, con su título y artista. Puedes cambiarlo después en Ajustes del Sistema.")
            .font(.body)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)

        VStack(spacing: 10) {
            Button {
                requestNotifications()
            } label: {
                Text("Permitir")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .frame(maxWidth: .infinity)
            .disabled(isRequestingAuthorization)

            Button("Ahora no") {
                finishFlow()
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .disabled(isRequestingAuthorization)
        }
    }

    private func requestNotifications() {
        guard !isRequestingAuthorization else { return }
        isRequestingAuthorization = true
        Task { @MainActor in
            await appState.requestNotificationAuthorization()
            isRequestingAuthorization = false
            finishFlow()
        }
    }

    private func finishFlow() {
        appState.markWelcomeSeen()
        dismiss()
    }
}

// MARK: - Helpers de UserNotifications (completion-handler → async)

private func notificationAuthorizationStatus() async -> UNAuthorizationStatus {
    await withCheckedContinuation { continuation in
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            continuation.resume(returning: settings.authorizationStatus)
        }
    }
}

private func requestAuthorization(options: UNAuthorizationOptions) async -> Bool {
    await withCheckedContinuation { continuation in
        UNUserNotificationCenter.current().requestAuthorization(options: options) { granted, _ in
            continuation.resume(returning: granted)
        }
    }
}
