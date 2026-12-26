import XCTest
import AppKit
import CoreGraphics
import ImageIO
@testable import MusicphileCore

final class ImageCacheTests: XCTestCase {
    private func makeTemporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("image-cache-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        addTeardownBlock {
            try? FileManager.default.removeItem(at: url)
        }
        return url
    }

    private func makeImage(width: Int = 1, height: Int = 1) throws -> CGImage {
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ), let image = context.makeImage() else {
            throw NSError(domain: "ImageCacheTests", code: 1)
        }
        return image
    }

    private func makePNGData() throws -> Data {
        let image = try makeImage(width: 4, height: 4)
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            data,
            "public.png" as CFString,
            1,
            nil
        ) else {
            throw NSError(domain: "ImageCacheTests", code: 2)
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else {
            throw NSError(domain: "ImageCacheTests", code: 3)
        }
        return data as Data
    }

    private func waitUntil(
        timeout: TimeInterval = 2,
        condition: @escaping @Sendable () -> Bool
    ) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return condition()
    }

    func testMemoryCacheEvictsOldestImageWhenCountLimitIsExceeded() async throws {
        let directory = try makeTemporaryDirectory()
        let cache = ImageCache(memoryCountLimit: 2, diskDirectory: directory)
        let first = URL(string: "https://example.com/first.png")!
        let second = URL(string: "https://example.com/second.png")!
        let third = URL(string: "https://example.com/third.png")!
        let image = try makeImage()

        await cache.storeMemory(image, for: first, maxPixel: 160)
        await cache.storeMemory(image, for: second, maxPixel: 160)
        await cache.storeMemory(image, for: third, maxPixel: 160)

        let firstInMemory = await cache.memoryImage(for: first, maxPixel: 160)
        let secondInMemory = await cache.memoryImage(for: second, maxPixel: 160)
        let thirdInMemory = await cache.memoryImage(for: third, maxPixel: 160)

        XCTAssertNil(firstInMemory)
        XCTAssertNotNil(secondInMemory)
        XCTAssertNotNil(thirdInMemory)
    }

    func testMemoryCacheSeparatesSameURLByDecodeSize() async throws {
        let directory = try makeTemporaryDirectory()
        let cache = ImageCache(diskDirectory: directory)
        let url = URL(string: "https://example.com/thumb.png")!
        let image = try makeImage()

        await cache.storeMemory(image, for: url, maxPixel: 160)

        let small = await cache.memoryImage(for: url, maxPixel: 160)
        let large = await cache.memoryImage(for: url, maxPixel: 600)

        XCTAssertNotNil(small)
        XCTAssertNil(large)
    }

    func testDiskCacheEvictsLeastRecentlyUsedWhenLimitIsExceeded() async throws {
        let directory = try makeTemporaryDirectory()
        let cache = ImageCache(diskByteLimit: 250, diskDirectory: directory)
        let first = URL(string: "https://example.com/a.png")!
        let second = URL(string: "https://example.com/b.png")!
        let third = URL(string: "https://example.com/c.png")!
        let data = Data(repeating: 7, count: 100)

        await cache.storeDiskData(data, for: first)
        await cache.storeDiskData(data, for: second)

        let firstFile = directory.appendingPathComponent(ImageCache.diskFileName(for: first))
        let secondFile = directory.appendingPathComponent(ImageCache.diskFileName(for: second))
        let thirdFile = directory.appendingPathComponent(ImageCache.diskFileName(for: third))

        try setAccessDate(Date(timeIntervalSince1970: 2_000), for: firstFile)
        try setAccessDate(Date(timeIntervalSince1970: 1_000), for: secondFile)

        let readData = await cache.diskData(for: first)
        XCTAssertEqual(readData, data)
        let updatedValues = try firstFile.resourceValues(forKeys: [.contentAccessDateKey])
        let updatedAccess = try XCTUnwrap(updatedValues.contentAccessDate)
        XCTAssertGreaterThan(updatedAccess, Date(timeIntervalSince1970: 2_000))

        await cache.storeDiskData(data, for: third)

        XCTAssertTrue(FileManager.default.fileExists(atPath: firstFile.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: secondFile.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: thirdFile.path))
    }

    func testDiskCacheFileNamesAreSHA256HashesOfURL() {
        let url = URL(string: "https://example.com/some/image.png")!
        let name = ImageCache.diskFileName(for: url)

        XCTAssertEqual(name.count, 64)
        XCTAssertFalse(name.contains("example.com"))
        XCTAssertFalse(name.contains("/"))
    }

    func testConcurrentRequestsForSameURLShareSingleDownload() async throws {
        let directory = try makeTemporaryDirectory()
        let pngData = try makePNGData()
        let release = DispatchSemaphore(value: 0)
        CountingURLProtocol.state.reset(data: pngData, release: release)

        let session = makeSession()
        let cache = ImageCache(diskDirectory: directory)
        let loader = ImageLoader(cache: cache, session: session)
        let url = URL(string: "https://example.com/shared.png")!

        let firstTask = Task { await loader.image(for: url, maxPixel: 160) }
        let started = await waitUntil { CountingURLProtocol.state.startCount >= 1 }
        XCTAssertTrue(started)

        let secondTask = Task { await loader.image(for: url, maxPixel: 160) }
        try? await Task.sleep(for: .milliseconds(100))

        release.signal()
        release.signal()

        let firstImage = await firstTask.value
        let secondImage = await secondTask.value

        XCTAssertNotNil(firstImage)
        XCTAssertNotNil(secondImage)
        XCTAssertEqual(CountingURLProtocol.state.startCount, 1)
    }

    func testCancellingOnlyRequestCancelsDownload() async throws {
        let directory = try makeTemporaryDirectory()
        let pngData = try makePNGData()
        CountingURLProtocol.state.reset(data: pngData, neverCompletes: true)

        let session = makeSession()
        let cache = ImageCache(diskDirectory: directory)
        let loader = ImageLoader(cache: cache, session: session)
        let url = URL(string: "https://example.com/cancel.png")!

        let task = Task { await loader.image(for: url, maxPixel: 160) }
        let started = await waitUntil { CountingURLProtocol.state.startCount >= 1 }
        XCTAssertTrue(started)

        task.cancel()
        let stopped = await waitUntil { CountingURLProtocol.state.stopCount >= 1 }
        let result = await task.value

        XCTAssertTrue(stopped)
        XCTAssertNil(result)
    }

    func testLoadingSecondTimeUsesCacheWithoutNetworkRequest() async throws {
        let directory = try makeTemporaryDirectory()
        let pngData = try makePNGData()
        CountingURLProtocol.state.reset(data: pngData)

        let session = makeSession()
        let cache = ImageCache(diskDirectory: directory)
        let loader = ImageLoader(cache: cache, session: session)
        let url = URL(string: "https://example.com/repeat.png")!

        let first = await loader.image(for: url, maxPixel: 160)
        let second = await loader.image(for: url, maxPixel: 160)
        await cache.removeAllMemory()
        let fromDisk = await loader.image(for: url, maxPixel: 160)

        XCTAssertNotNil(first)
        XCTAssertNotNil(second)
        XCTAssertNotNil(fromDisk)
        XCTAssertEqual(CountingURLProtocol.state.startCount, 1)
    }

    private func makeSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [CountingURLProtocol.self]
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: configuration)
    }

    private func setAccessDate(_ date: Date, for url: URL) throws {
        var mutableURL = url
        var values = URLResourceValues()
        values.contentAccessDate = date
        try mutableURL.setResourceValues(values)
    }
}

private final class CountingURLProtocolState: @unchecked Sendable {
    private let lock = NSLock()
    private var starts = 0
    private var stops = 0
    private var responseData = Data()
    private var release: DispatchSemaphore?
    private var neverCompletes = false

    var startCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return starts
    }

    var stopCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return stops
    }

    func reset(
        data: Data,
        neverCompletes: Bool = false,
        release: DispatchSemaphore? = nil
    ) {
        lock.lock()
        defer { lock.unlock() }
        starts = 0
        stops = 0
        responseData = data
        self.neverCompletes = neverCompletes
        self.release = release
    }

    func beginRequest() -> (data: Data, neverCompletes: Bool, release: DispatchSemaphore?) {
        lock.lock()
        defer { lock.unlock() }
        starts += 1
        return (responseData, neverCompletes, release)
    }

    func recordStop() {
        lock.lock()
        defer { lock.unlock() }
        stops += 1
    }
}

private final class CountingURLProtocol: URLProtocol {
    static let state = CountingURLProtocolState()

    private let lock = NSLock()
    private var cancelled = false

    override class func canInit(with request: URLRequest) -> Bool {
        true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        lock.lock()
        cancelled = false
        lock.unlock()

        let configuration = Self.state.beginRequest()
        if configuration.neverCompletes {
            return
        }
        if let release = configuration.release {
            _ = release.wait(timeout: .now() + 5)
        }
        lock.lock()
        let isCancelled = cancelled
        lock.unlock()
        guard !isCancelled else { return }

        guard let url = request.url,
              let response = HTTPURLResponse(
                  url: url,
                  statusCode: 200,
                  httpVersion: "HTTP/1.1",
                  headerFields: ["Content-Type": "image/png"]
              ) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: configuration.data)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {
        lock.lock()
        cancelled = true
        lock.unlock()
        Self.state.recordStop()
    }
}
