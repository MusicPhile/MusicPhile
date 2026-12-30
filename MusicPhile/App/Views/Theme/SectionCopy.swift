import Foundation

/// Subtítulos editoriales fijos para las secciones de Inicio.
enum SectionCopy {
    static let subtitles: [String: String] = [
        "recently played": "Pick up where you left off",
        "reproducido recientemente": "Pick up where you left off",
        "escuchado recientemente": "Pick up where you left off",
        "relax": "For slower moments",
        "mood": "For slower moments",
        "relajarse": "For slower moments",
        "álbumes": "Fresh releases to explore",
        "albums": "Fresh releases to explore"
    ]

    static func subtitle(for sectionTitle: String) -> String? {
        let normalized = sectionTitle.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let exact = subtitles[normalized] {
            return exact
        }
        for (key, value) in subtitles where normalized.contains(key) {
            return value
        }
        return nil
    }
}
