import AVFoundation
import XCTest
@testable import MusicphileCore

final class ErrorMappingTests: XCTestCase {
    private func loadFixture(_ name: String) throws -> [String: Any] {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures")
            .appendingPathComponent("\(name).json")
        let data = try Data(contentsOf: url)
        let object = try JSONSerialization.jsonObject(with: data)
        return try XCTUnwrap(object as? [String: Any])
    }

    func testURLErrorsMapToNetworkUnavailableOrTimeout() {
        let networkCases: [URLError.Code] = [
            .notConnectedToInternet,
            .networkConnectionLost,
            .cannotFindHost,
            .cannotConnectToHost,
            .dnsLookupFailed,
            .dataNotAllowed,
            .internationalRoamingOff,
            .callIsActive,
            .secureConnectionFailed
        ]
        for code in networkCases {
            XCTAssertEqual(
                MusicphileError(from: URLError(code)),
                .networkUnavailable,
                "URLError \(code.rawValue) debería mapear a networkUnavailable"
            )
        }
        XCTAssertEqual(
            MusicphileError(from: URLError(.timedOut)),
            .timeout
        )
    }

    func testInnerTubeErrorsMapToTypedErrors() {
        XCTAssertEqual(
            MusicphileError(from: InnerTubeError.http(429)),
            .rateLimited
        )
        XCTAssertEqual(
            MusicphileError(from: InnerTubeError.http(503)),
            .serviceUnavailable(statusCode: 503)
        )
        XCTAssertEqual(
            MusicphileError(from: InnerTubeError.http(500)),
            .serviceUnavailable(statusCode: 500)
        )
        XCTAssertEqual(
            MusicphileError(from: InnerTubeError.http(404)),
            .unexpectedResponse
        )
        XCTAssertEqual(
            MusicphileError(from: InnerTubeError.badJSON),
            .unexpectedResponse
        )
        XCTAssertEqual(
            MusicphileError(from: InnerTubeError.apiError("detalle")),
            .unexpectedResponse
        )
        XCTAssertEqual(
            MusicphileError(from: InnerTubeError.noResults, query: "daft punk"),
            .noResults(query: "daft punk")
        )
        XCTAssertEqual(
            MusicphileError(from: InnerTubeError.noStreamingData),
            .unexpectedResponse
        )
        XCTAssertEqual(
            MusicphileError(from: InnerTubeError.cipheredStream),
            .cipheredStream
        )
        XCTAssertEqual(
            MusicphileError(from: InnerTubeError.noAudioFormat),
            .noAudioStream
        )
    }

    func testAVFoundationErrorMapsToPlaybackFailed() {
        let error = NSError(domain: AVFoundationErrorDomain, code: -11800)
        XCTAssertEqual(
            MusicphileError(from: error),
            .playbackFailed
        )
    }

    func testSearchParserValidEmptyResponseThrowsNoResults() {
        let json: [String: Any] = ["contents": [String: Any]()]
        XCTAssertThrowsError(try SearchParser.searchResult(from: json, query: "daft punk")) { error in
            XCTAssertEqual(error as? MusicphileError, .noResults(query: "daft punk"))
        }
    }

    func testSearchParserUnexpectedStructureThrowsUnexpectedResponse() {
        let missingContents: [String: Any] = ["estructura": ["distinta": true]]
        XCTAssertThrowsError(
            try SearchParser.searchResult(from: missingContents, query: "daft punk")
        ) { error in
            XCTAssertEqual(error as? MusicphileError, .unexpectedResponse)
        }

        let unknownContents: [String: Any] = ["contents": ["estructura": ["distinta": true]]]
        XCTAssertThrowsError(
            try SearchParser.searchResult(from: unknownContents, query: "daft punk")
        ) { error in
            XCTAssertEqual(error as? MusicphileError, .unexpectedResponse)
        }
    }

    func testSearchParserValidFixtureReturnsTracks() throws {
        let json = try loadFixture("search")
        let result = try SearchParser.searchResult(from: json, query: "daft punk")
        XCTAssertFalse(result.tracks.isEmpty)
    }

    func testPlayabilityStatusNotOKProducesNotPlayableWithReason() throws {
        var json = try loadFixture("player")
        json["playabilityStatus"] = [
            "status": "UNPLAYABLE",
            "reason": "Esta pista no está disponible en tu región"
        ]

        XCTAssertThrowsError(try StreamSelector.bestAudioStream(from: json)) { error in
            XCTAssertEqual(
                error as? MusicphileError,
                .notPlayable(reason: "Esta pista no está disponible en tu región")
            )
        }
    }

    func testPlayabilityStatusWithoutReasonUsesNilReason() {
        let json: [String: Any] = [
            "playabilityStatus": ["status": "LOGIN_REQUIRED"]
        ]
        XCTAssertThrowsError(try StreamSelector.bestAudioStream(from: json)) { error in
            XCTAssertEqual(error as? MusicphileError, .notPlayable(reason: nil))
        }
    }

    func testAllUserMessagesAreNonEmptyAndEndWithPeriod() {
        let errors: [MusicphileError] = [
            .networkUnavailable,
            .timeout,
            .serviceUnavailable(statusCode: 503),
            .rateLimited,
            .unexpectedResponse,
            .noResults(query: "daft punk"),
            .notPlayable(reason: "detalle interno"),
            .noAudioStream,
            .cipheredStream,
            .playbackFailed
        ]

        for error in errors {
            XCTAssertFalse(error.userMessage.isEmpty, "Mensaje vacío para \(error)")
            XCTAssertTrue(
                error.userMessage.hasSuffix("."),
                "El mensaje de \(error) debe terminar en punto: \(error.userMessage)"
            )
        }
        XCTAssertEqual(
            MusicphileError.networkUnavailable.userMessage,
            "No hay conexión a internet."
        )
        XCTAssertEqual(
            MusicphileError.noResults(query: "daft punk").userMessage,
            "No encontramos resultados para «daft punk»."
        )
        XCTAssertFalse(
            MusicphileError.serviceUnavailable(statusCode: 503).userMessage.contains("503")
        )
        XCTAssertFalse(
            MusicphileError.unexpectedResponse.userMessage.contains("JSON")
        )
    }

    func testClientMapsURLSessionErrorsToMusicphileError() async {
        StubURLProtocol.state.reset(error: URLError(.notConnectedToInternet))
        let client = InnerTubeClient(session: makeSession())
        do {
            _ = try await client.search("daft punk")
            XCTFail("Se esperaba un error")
        } catch {
            XCTAssertEqual(error as? MusicphileError, .networkUnavailable)
        }
    }

    func testClientMapsHTTPStatusCodesToTypedErrors() async {
        StubURLProtocol.state.reset(statusCode: 503, body: Data())
        let client = InnerTubeClient(session: makeSession())
        do {
            _ = try await client.search("daft punk")
            XCTFail("Se esperaba un error")
        } catch {
            XCTAssertEqual(error as? MusicphileError, .serviceUnavailable(statusCode: 503))
        }

        StubURLProtocol.state.reset(statusCode: 429, body: Data())
        do {
            _ = try await client.search("daft punk")
            XCTFail("Se esperaba un error")
        } catch {
            XCTAssertEqual(error as? MusicphileError, .rateLimited)
        }
    }

    func testClientThrowsNoResultsForValidEmptySearchResponse() async {
        let body = Data(#"{"contents":{}}"#.utf8)
        StubURLProtocol.state.reset(statusCode: 200, body: body)
        let client = InnerTubeClient(session: makeSession())
        do {
            _ = try await client.search("daft punk")
            XCTFail("Se esperaba un error")
        } catch {
            XCTAssertEqual(error as? MusicphileError, .noResults(query: "daft punk"))
        }
    }

    private func makeSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: configuration)
    }
}

private final class StubURLProtocolState: @unchecked Sendable {
    private let lock = NSLock()
    private var statusCode = 200
    private var body = Data()
    private var error: Error?

    func reset(statusCode: Int = 200, body: Data = Data(), error: Error? = nil) {
        lock.lock()
        defer { lock.unlock() }
        self.statusCode = statusCode
        self.body = body
        self.error = error
    }

    func snapshot() -> (statusCode: Int, body: Data, error: Error?) {
        lock.lock()
        defer { lock.unlock() }
        return (statusCode, body, error)
    }
}

private final class StubURLProtocol: URLProtocol {
    static let state = StubURLProtocolState()

    override class func canInit(with request: URLRequest) -> Bool {
        true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        let snapshot = Self.state.snapshot()
        if let error = snapshot.error {
            client?.urlProtocol(self, didFailWithError: error)
            return
        }
        guard let url = request.url,
              let response = HTTPURLResponse(
                  url: url,
                  statusCode: snapshot.statusCode,
                  httpVersion: "HTTP/1.1",
                  headerFields: ["Content-Type": "application/json"]
              ) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: snapshot.body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
