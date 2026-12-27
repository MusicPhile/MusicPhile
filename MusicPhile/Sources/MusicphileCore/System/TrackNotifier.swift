import AppKit
import Foundation
import UserNotifications

/// Notifica al sistema al empezar una pista nueva, solo si el usuario ha
/// concedido el permiso de notificaciones y no lo ha desactivado en Ajustes.
///
/// No pide permiso nunca; si no está concedido, no hace nada.
@MainActor
final class TrackNotifier {
    static let shared = TrackNotifier()

    private let center = UNUserNotificationCenter.current()
    private let defaults = UserDefaults.standard

    private static let notificationIdentifier = "now-playing"
    private static let notifyTrackStartKey = "notifyTrackStart"

    private init() {}

    /// Notifica el inicio de `track`. `artwork` es la portada ya cacheada
    /// (o `nil` si no hay); nunca se descarga una portada solo para notificar.
    func notify(track: Track, artwork: CGImage?) async {
        guard await isAuthorized() else { return }
        guard notificationsEnabled else { return }

        let content = UNMutableNotificationContent()
        content.title = track.title
        content.body = track.artist
        content.sound = nil

        var attachments: [UNNotificationAttachment] = []
        if let artwork, let attachment = self.attachment(for: artwork) {
            attachments.append(attachment)
        }
        content.attachments = attachments

        let request = UNNotificationRequest(
            identifier: Self.notificationIdentifier,
            content: content,
            trigger: nil
        )
        await add(request)
    }

    // MARK: - Estado

    /// `true` por defecto si no se ha establecido el valor en UserDefaults.
    private var notificationsEnabled: Bool {
        guard defaults.object(forKey: Self.notifyTrackStartKey) != nil else { return true }
        return defaults.bool(forKey: Self.notifyTrackStartKey)
    }

    /// Consulta el estado real de autorización al sistema (equivalente a
    /// `AppState.notificationsAuthorized`; no vuelve a pedir permiso).
    private func isAuthorized() async -> Bool {
        await withCheckedContinuation { continuation in
            center.getNotificationSettings { settings in
                let authorized = settings.authorizationStatus == .authorized
                    || settings.authorizationStatus == .provisional
                continuation.resume(returning: authorized)
            }
        }
    }

    // MARK: - Adjunto de portada (solo caché)

    private func attachment(for image: CGImage) -> UNNotificationAttachment? {
        guard let data = Self.pngData(for: image) else { return nil }
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(Self.notificationIdentifier)-\(UUID().uuidString).png")
        do {
            try data.write(to: tempURL, options: .atomic)
            let attachment = try UNNotificationAttachment(
                identifier: "cover",
                url: tempURL,
                options: nil
            )
            // El sistema ya ha copiado el adjunto; borramos el temporal.
            try? FileManager.default.removeItem(at: tempURL)
            return attachment
        } catch {
            try? FileManager.default.removeItem(at: tempURL)
            return nil
        }
    }

    private static func pngData(for image: CGImage) -> Data? {
        let rep = NSBitmapImageRep(cgImage: image)
        return rep.representation(using: .png, properties: [:])
    }

    // MARK: - Centro de notificaciones

    private func add(_ request: UNNotificationRequest) async {
        await withCheckedContinuation { continuation in
            center.add(request) { _ in
                continuation.resume()
            }
        }
    }
}
