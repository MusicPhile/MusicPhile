import Foundation
import ImageIO

/// Cargador de miniaturas con deduplicación y cancelación. Orden de búsqueda:
/// memoria, disco y red. Nunca registra URLs completas.
public actor ImageLoader {
    public static let shared = ImageLoader()

    private struct Download {
        let task: Task<Data?, Never>
        var waiters: Set<UUID>
    }

    private let cache: ImageCache
    private let session: URLSession
    private var downloads: [URL: Download] = [:]

    public init(cache: ImageCache = .shared, session: URLSession = .shared) {
        self.cache = cache
        self.session = session
    }

    /// Limpieza de disco al arrancar la app: tarea destacada en segundo plano
    /// con prioridad `.utility`, fuera del hilo principal.
    public nonisolated static func scheduleStartupDiskCleanup(cache: ImageCache = .shared) {
        Task.detached(priority: .utility) {
            await cache.cleanupDiskIfNeeded()
        }
    }

    public func image(for url: URL, maxPixel: Int) async -> CGImage? {
        let pixelSize = min(max(maxPixel, 1), 600)

        if let image = await cache.memoryImage(for: url, maxPixel: pixelSize) {
            return image
        }
        if Task.isCancelled { return nil }

        if let data = await cache.diskData(for: url) {
            if Task.isCancelled { return nil }
            if let image = Self.decode(data: data, maxPixel: pixelSize) {
                await cache.storeMemory(image, for: url, maxPixel: pixelSize)
                return image
            }
        }
        if Task.isCancelled { return nil }

        guard let data = await downloadData(for: url) else { return nil }
        if Task.isCancelled { return nil }
        guard let image = Self.decode(data: data, maxPixel: pixelSize) else { return nil }

        await cache.storeMemory(image, for: url, maxPixel: pixelSize)
        await cache.storeDiskData(data, for: url)
        return image
    }

    private func downloadData(for url: URL) async -> Data? {
        let waiterID = UUID()
        let task: Task<Data?, Never>

        if let existing = downloads[url] {
            downloads[url]?.waiters.insert(waiterID)
            task = existing.task
        } else {
            let session = self.session
            let created = Task<Data?, Never> {
                await Self.fetch(url: url, session: session)
            }
            downloads[url] = Download(task: created, waiters: [waiterID])
            task = created
        }

        let data = await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            Task { await self.cancelWaiter(waiterID, for: url) }
        }

        releaseWaiter(waiterID, for: url)
        return Task.isCancelled ? nil : data
    }

    private func cancelWaiter(_ waiterID: UUID, for url: URL) {
        guard var download = downloads[url],
              download.waiters.remove(waiterID) != nil else {
            return
        }
        if download.waiters.isEmpty {
            downloads[url] = nil
            download.task.cancel()
        } else {
            downloads[url] = download
        }
    }

    private func releaseWaiter(_ waiterID: UUID, for url: URL) {
        guard var download = downloads[url] else { return }
        download.waiters.remove(waiterID)
        if download.waiters.isEmpty {
            downloads[url] = nil
        } else {
            downloads[url] = download
        }
    }

    private nonisolated static func fetch(url: URL, session: URLSession) async -> Data? {
        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        do {
            let (data, response) = try await session.data(for: request)
            if Task.isCancelled { return nil }
            if let http = response as? HTTPURLResponse,
               !(200..<300).contains(http.statusCode) {
                return nil
            }
            return data
        } catch {
            return nil
        }
    }

    private nonisolated static func decode(data: Data, maxPixel: Int) -> CGImage? {
        ImageCache.decode(data: data, maxPixel: maxPixel)
    }
}
