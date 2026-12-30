import CoreGraphics
import Foundation

/// Lógica pura de extracción y ajuste de color dominante desde una carátula.
public enum DominantColorMath {
    public struct HSB: Equatable, Sendable {
        public let hue: CGFloat
        public let saturation: CGFloat
        public let brightness: CGFloat

        public init(hue: CGFloat, saturation: CGFloat, brightness: CGFloat) {
            self.hue = hue
            self.saturation = saturation
            self.brightness = brightness
        }
    }

    public struct RGB: Equatable, Sendable {
        public let red: CGFloat
        public let green: CGFloat
        public let blue: CGFloat

        public init(red: CGFloat, green: CGFloat, blue: CGFloat) {
            self.red = red
            self.green = green
            self.blue = blue
        }
    }

    /// Asegura saturación mínima de 0.35 y brillo entre 0.35 y 0.85.
    public static func clampedHSB(hue: CGFloat, saturation: CGFloat, brightness: CGFloat) -> HSB {
        HSB(
            hue: min(max(hue, 0), 1),
            saturation: max(saturation, 0.35),
            brightness: min(max(brightness, 0.35), 0.85)
        )
    }

    /// Reduce la imagen a 32×32 y promedia sus píxeles RGB en el rango 0...1.
    public static func averageRGB(from cgImage: CGImage) -> RGB? {
        let size = 32
        let bytesPerPixel = 4
        let bytesPerRow = size * bytesPerPixel
        var rawData = [UInt8](repeating: 0, count: size * bytesPerRow)

        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                  data: &rawData,
                  width: size,
                  height: size,
                  bitsPerComponent: 8,
                  bytesPerRow: bytesPerRow,
                  space: colorSpace,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else {
            return nil
        }

        context.interpolationQuality = .medium
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: size, height: size))

        var redSum: Double = 0
        var greenSum: Double = 0
        var blueSum: Double = 0
        let pixelCount = Double(size * size)

        for i in stride(from: 0, to: rawData.count, by: bytesPerPixel) {
            redSum += Double(rawData[i]) / 255.0
            greenSum += Double(rawData[i + 1]) / 255.0
            blueSum += Double(rawData[i + 2]) / 255.0
        }

        return RGB(
            red: CGFloat(redSum / pixelCount),
            green: CGFloat(greenSum / pixelCount),
            blue: CGFloat(blueSum / pixelCount)
        )
    }
}
