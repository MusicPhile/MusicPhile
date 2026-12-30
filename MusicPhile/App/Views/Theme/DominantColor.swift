import AppKit
import Combine
import CoreGraphics
import MusicphileCore
import SwiftUI

/// Cachea en memoria el color dominante de la carátula por `videoId`.
@MainActor
final class DominantColorCache: ObservableObject {
    static let shared = DominantColorCache()

    private var cache: [String: Color] = [:]

    private init() {}

    func color(for videoID: String?) -> Color {
        guard let videoID, !videoID.isEmpty else { return .accentColor }
        return cache[videoID] ?? .accentColor
    }

    func resolve(videoID: String, imageURL: URL?) async -> Color {
        if let cached = cache[videoID] {
            return cached
        }
        guard let imageURL,
              let cgImage = await ImageLoader.shared.image(for: imageURL, maxPixel: 64),
              let avg = DominantColorMath.averageRGB(from: cgImage) else {
            return .accentColor
        }

        let avgColor = NSColor(calibratedRed: avg.red, green: avg.green, blue: avg.blue, alpha: 1.0)
        var hue: CGFloat = 0
        var saturation: CGFloat = 0
        var brightness: CGFloat = 0
        var alpha: CGFloat = 0
        avgColor.getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)

        let clamped = DominantColorMath.clampedHSB(
            hue: hue,
            saturation: saturation,
            brightness: brightness
        )
        let color = Color(
            nsColor: NSColor(
                calibratedHue: clamped.hue,
                saturation: clamped.saturation,
                brightness: clamped.brightness,
                alpha: 1.0
            )
        )
        cache[videoID] = color
        return color
    }
}
