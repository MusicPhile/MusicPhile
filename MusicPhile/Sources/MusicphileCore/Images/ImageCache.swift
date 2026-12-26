import AppKit
import CryptoKit
import Foundation
import ImageIO
import os

/// Caché de miniaturas con dos niveles: memoria (NSCache) y disco (LRU por
/// fecha de acceso). El actor serializa las operaciones de disco para no
/// bloquear el hilo principal.
public actor ImageCache {
    public static let defaultMemoryCostLimit = 30 * 1024 * 1024
    public static let defaultMemoryCountLimit = 200
    public static let defaultDiskByteLimit = 80 * 1024 * 1024

    public static let shared = ImageCache()

    private static let logger = Logger(subsystem: "com.musicphile", category: "images")

    private let memory = NSCache<NSURL, NSImage>()
    private let diskByteLimit: Int
    private let diskDirectory: URL
    private let fileManager = FileManager.default

    public init(
        memoryTotalCostLimit: Int = ImageCache.defaultMemoryCostLimit,
        memoryCountLimit: Int = ImageCache.defaultMemoryCountLimit,
        diskByteLimit: Int = ImageCache.defaultDiskByteLimit,
        diskDirectory: URL? = nil
    ) {
        memory.totalCostLimit = memoryTotalCostLimit
        memory.countLimit = memoryCountLimit
        self.diskByteLimit = diskByteLimit
        self.diskDirectory = diskDirectory ?? Self.defaultDiskDirectory()
    }

    // MARK: - Memoria

    public func memoryImage(for url: URL, maxPixel: Int) -> CGImage? {
        let key = Self.memoryKey(for: url, maxPixel: maxPixel)
        guard let image = memory.object(forKey: key) else { return nil }
        return image.cgImage(forProposedRect: nil, context: nil, hints: nil)
    }

    public func storeMemory(_ image: CGImage, for url: URL, maxPixel: Int) {
        let key = Self.memoryKey(for: url, maxPixel: maxPixel)
        let size = NSSize(width: image.width, height: image.height)
        let nsImage = NSImage(cgImage: image, size: size)
        let cost = image.width * image.height * 4
        memory.setObject(nsImage, forKey: key, cost: cost)
    }

    public func removeAllMemory() {
        memory.removeAllObjects()
    }

    // MARK: - Disco

    public func diskData(for url: URL) -> Data? {
        let fileURL = diskFileURL(for: url)
        guard fileManager.fileExists(atPath: fileURL.path) else { return nil }
        guard let data = try? Data(contentsOf: fileURL) else { return nil }
        touch(fileURL)
        Self.logger.debug("Disco hit \(Self.shortHash(for: url), privacy: .public)")
        return data
    }

    public func storeDiskData(_ data: Data, for url: URL) {
        ensureDiskDirectory()
        let fileURL = diskFileURL(for: url)
        do {
            try data.write(to: fileURL, options: .atomic)
            touch(fileURL)
        } catch {
            Self.logger.error(
                "Error al escribir imagen \(Self.shortHash(for: url), privacy: .public): \(error.localizedDescription, privacy: .public)"
            )
            return
        }
        pruneDiskIfNeeded()
    }

    /// Elimina los archivos menos usados recientemente hasta respetar el límite.
    public func cleanupDiskIfNeeded() {
        pruneDiskIfNeeded()
    }

    public var diskUsageInBytes: Int {
        diskEntries().reduce(0) { $0 + $1.size }
    }

    public nonisolated static func diskFileName(for url: URL) -> String {
        let digest = SHA256.hash(data: Data(url.absoluteString.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    public nonisolated static func shortHash(for url: URL) -> String {
        String(diskFileName(for: url).prefix(8))
    }

    // MARK: - Decodificación

    /// Decodifica directamente al tamaño solicitado sin cargar la imagen
    /// completa en memoria.
    public nonisolated static func decode(data: Data, maxPixel: Int) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            return nil
        }
        let pixelSize = min(max(maxPixel, 1), 600)
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: pixelSize
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    // MARK: - Interno

    private nonisolated static func defaultDiskDirectory() -> URL {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
        return caches
            .appendingPathComponent("com.musicphile", isDirectory: true)
            .appendingPathComponent("images", isDirectory: true)
    }

    private nonisolated static func memoryKey(for url: URL, maxPixel: Int) -> NSURL {
        let identifier = "\(url.absoluteString)#\(maxPixel)"
        if let key = NSURL(string: identifier) {
            return key
        }
        return url as NSURL
    }

    private func diskFileURL(for url: URL) -> URL {
        diskDirectory.appendingPathComponent(Self.diskFileName(for: url), isDirectory: false)
    }

    private func ensureDiskDirectory() {
        guard !fileManager.fileExists(atPath: diskDirectory.path) else { return }
        do {
            try fileManager.createDirectory(at: diskDirectory, withIntermediateDirectories: true)
        } catch {
            Self.logger.error("No se pudo crear la carpeta de caché: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func touch(_ url: URL) {
        var mutableURL = url
        var values = URLResourceValues()
        values.contentAccessDate = Date()
        try? mutableURL.setResourceValues(values)
    }

    private struct DiskEntry {
        let url: URL
        let accessDate: Date
        let size: Int
    }

    private func diskEntries() -> [DiskEntry] {
        let keys: Set<URLResourceKey> = [.contentAccessDateKey, .contentModificationDateKey, .fileSizeKey]
        guard let urls = try? fileManager.contentsOfDirectory(
            at: diskDirectory,
            includingPropertiesForKeys: Array(keys),
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }
        return urls.compactMap { url in
            guard let values = try? url.resourceValues(forKeys: keys),
                  let size = values.fileSize else {
                return nil
            }
            let date = values.contentAccessDate ?? values.contentModificationDate ?? .distantPast
            return DiskEntry(url: url, accessDate: date, size: size)
        }
    }

    private func pruneDiskIfNeeded() {
        var entries = diskEntries()
        var total = entries.reduce(0) { $0 + $1.size }
        guard total > diskByteLimit else { return }

        entries.sort { $0.accessDate < $1.accessDate }
        for entry in entries {
            if total <= diskByteLimit { break }
            do {
                try fileManager.removeItem(at: entry.url)
                total -= entry.size
                Self.logger.debug("Evictada imagen \(entry.url.lastPathComponent.prefix(8), privacy: .public)")
            } catch {
                Self.logger.error("No se pudo evictar imagen: \(error.localizedDescription, privacy: .public)")
            }
        }
    }
}
