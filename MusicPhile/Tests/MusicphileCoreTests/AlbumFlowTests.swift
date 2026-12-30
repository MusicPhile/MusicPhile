import XCTest
@testable import MusicphileCore

/// Pruebas del flujo de álbum: `browseAlbum(browseId:)` contra el fixture
/// real `album.json` servido por un `URLProtocol` de prueba, y la extracción
/// del `browseId` de álbum en los resultados de búsqueda.
final class AlbumFlowTests: XCTestCase {
    private func fixtureData(_ name: String) throws -> Data {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures")
            .appendingPathComponent("\(name).json")
        return try Data(contentsOf: url)
    }

    // MARK: - browseAlbum

    func testBrowseAlbumReturnsFixtureWithTracks() async throws {
        let body = try fixtureData("album")
        AlbumStubURLProtocol.state.reset(statusCode: 200, body: body)
        let client = InnerTubeClient(session: makeSession())

        let json = try await client.browseAlbum(browseId: "MPREb_7ltM34kr0mH")

        // La petición fue al endpoint /browse.
        let request = try XCTUnwrap(AlbumStubURLProtocol.lastRequest)
        XCTAssertEqual(request.url?.path, "/youtubei/v1/browse")

        // El cuerpo lleva el browseId cuando URLSession lo entrega directo
        // (si viene por httpBodyStream el stub lo captura igualmente).
        if let requestBody = AlbumStubURLProtocol.lastBody {
            let bodyText = String(decoding: requestBody, as: UTF8.self)
            XCTAssertTrue(
                bodyText.contains("MPREb_7ltM34kr0mH"),
                "El cuerpo de la petición debe llevar el browseId del álbum"
            )
        }

        // La respuesta cruda tiene la estructura de browse.
        XCTAssertNotNil(json["contents"])

        // Y el parser encuentra pistas reales con IDs no vacíos.
        let album = try XCTUnwrap(AlbumParser.parse(from: json, browseId: "MPREb_7ltM34kr0mH"))
        let tracks = try XCTUnwrap(album.tracks)
        XCTAssertFalse(tracks.isEmpty, "El fixture album.json debe traer pistas")
        for track in tracks {
            XCTAssertFalse(track.id.isEmpty, "Track con id vacío: '\(track.title)'")
        }
    }

    func testBrowseAlbumEmptyBrowseIdThrowsUnexpectedResponse() async {
        AlbumStubURLProtocol.state.reset(statusCode: 200, body: Data())
        let client = InnerTubeClient(session: makeSession())
        do {
            _ = try await client.browseAlbum(browseId: "   ")
            XCTFail("Se esperaba un error")
        } catch {
            XCTAssertEqual(error as? MusicphileError, .unexpectedResponse)
        }
    }

    func testBrowseAlbumMapsHTTPErrorToMusicphileError() async {
        AlbumStubURLProtocol.state.reset(statusCode: 503, body: Data())
        let client = InnerTubeClient(session: makeSession())
        do {
            _ = try await client.browseAlbum(browseId: "MPREb_7ltM34kr0mH")
            XCTFail("Se esperaba un error")
        } catch {
            XCTAssertEqual(
                error as? MusicphileError,
                .serviceUnavailable(statusCode: 503)
            )
        }
    }

    // MARK: - Clasificación de resultados de búsqueda

    func testSearchClassifiesSongsAndAlbumsWithBrowseId() async throws {
        let albumRow: [String: Any] = [
            "flexColumns": [
                ["musicResponsiveListItemFlexColumnRenderer": [
                    "text": ["runs": [["text": "Álbum de prueba"]]]
                ]],
                ["musicResponsiveListItemFlexColumnRenderer": [
                    "text": ["runs": [
                        ["text": "Álbum"], ["text": " • "],
                        ["text": "Artista de Prueba"], ["text": " • "],
                        ["text": "2020"]
                    ]]
                ]]
            ],
            "navigationEndpoint": ["browseEndpoint": [
                "browseId": "MPREb_TEST123",
                "browseEndpointContextSupportedConfigs": [
                    "browseEndpointContextMusicConfig": ["pageType": "MUSIC_PAGE_TYPE_ALBUM"]
                ]
            ]]
        ]
        let body = try searchPayload(rows: [
            ["playlistItemData": ["videoId": "abc123"],
             "flexColumns": [["musicResponsiveListItemFlexColumnRenderer": [
                 "text": ["runs": [["text": "Canción de prueba"]]]
             ]]]],
            albumRow
        ])
        AlbumStubURLProtocol.state.reset(statusCode: 200, body: body)
        let client = InnerTubeClient(session: makeSession())

        let result = try await client.search("prueba")

        let song = try XCTUnwrap(result.items.first { $0.kind == .song })
        XCTAssertEqual(song.id, "abc123")
        XCTAssertEqual(song.title, "Canción de prueba")

        let album = try XCTUnwrap(result.items.first { $0.kind == .album })
        XCTAssertEqual(album.id, "MPREb_TEST123")
        XCTAssertEqual(album.browseId, "MPREb_TEST123")
        XCTAssertEqual(album.title, "Álbum de prueba")
        XCTAssertEqual(album.artist, "Artista de Prueba")
    }

    func testSearchAlbumWithoutBrowseIdHasNilBrowseId() async throws {
        // Respuesta sin browseId en la fila del álbum (caso del fixture
        // sanitizado): el item sigue siendo álbum pero con browseId nil.
        let albumRow: [String: Any] = [
            "flexColumns": [
                ["musicResponsiveListItemFlexColumnRenderer": [
                    "text": ["runs": [["text": "Álbum sin id"]]]
                ]]
            ],
            "navigationEndpoint": ["browseEndpoint": [
                "browseEndpointContextSupportedConfigs": [
                    "browseEndpointContextMusicConfig": ["pageType": "MUSIC_PAGE_TYPE_ALBUM"]
                ]
            ]]
        ]
        let body = try searchPayload(rows: [albumRow])
        AlbumStubURLProtocol.state.reset(statusCode: 200, body: body)
        let client = InnerTubeClient(session: makeSession())

        let result = try await client.search("prueba")

        let album = try XCTUnwrap(result.items.first { $0.kind == .album })
        XCTAssertNil(album.browseId)
        XCTAssertTrue(album.id.hasPrefix("album-"))
    }

    func testSearchClassifiesFixtureItems() async throws {
        // Estructura real del fixture search.json (31 renderers):
        // 14 canciones con videoId, 3 filas de álbum, 6 de playlist y 2 de
        // artista; 6 (3 canales de usuario + 3 pódcasts) sin categoría →
        // skipped. Los browseId de álbumes/artistas fueron eliminados al
        // sanitizar; las playlists conservan playlistId en el overlay.
        let body = try fixtureData("search")
        AlbumStubURLProtocol.state.reset(statusCode: 200, body: body)
        let client = InnerTubeClient(session: makeSession())

        let result = try await client.search("daft punk")

        XCTAssertFalse(result.items.isEmpty)
        XCTAssertFalse(
            result.items.filter { $0.kind == .song }.isEmpty,
            "Debe haber canciones"
        )

        let albums = result.items.filter { $0.kind == .album }
        XCTAssertEqual(albums.count, 3, "El fixture trae 3 filas de álbum")
        XCTAssertTrue(
            albums.allSatisfy { $0.browseId == nil },
            "Álbumes del fixture sin browseId (sanitizado): browseId nil"
        )
        XCTAssertTrue(
            albums.contains { $0.title == "Discovery" },
            "Uno de los álbumes del fixture es «Discovery»"
        )

        let playlists = result.items.filter { $0.kind == .playlist }
        XCTAssertEqual(playlists.count, 6, "El fixture trae 6 filas de playlist")
        XCTAssertTrue(
            playlists.allSatisfy { $0.browseId != nil },
            "Las playlists usan el playlistId del overlay como browseId"
        )

        let artists = result.items.filter { $0.kind == .artist }
        XCTAssertEqual(artists.count, 2, "El fixture trae 2 filas de artista")
        XCTAssertTrue(artists.allSatisfy { $0.browseId == nil })
        XCTAssertTrue(
            artists.contains { $0.title == "The Weeknd" },
            "Uno de los artistas del fixture es «The Weeknd»"
        )

        XCTAssertEqual(result.skipped, 6, "3 canales de usuario + 3 pódcasts")
    }

    func testSearchWithFilterSendsParamsInBody() async throws {
        // Verifica que el filtro viaja en el cuerpo como `params` y que una
        // respuesta válida con lista vacía no lanza error con filtro activo.
        let emptyBody = Data(#"{"contents":{"tabbedSearchResultsRenderer":{"tabs":[]}}}"#.utf8)
        AlbumStubURLProtocol.state.reset(statusCode: 200, body: emptyBody)
        let client = InnerTubeClient(session: makeSession())

        let result = try await client.search("prueba", filter: .albums)
        XCTAssertTrue(result.items.isEmpty)

        let requestBody = try XCTUnwrap(AlbumStubURLProtocol.lastBody)
        let bodyJSON = try XCTUnwrap(
            JSONSerialization.jsonObject(with: requestBody) as? [String: Any]
        )
        XCTAssertEqual(bodyJSON["params"] as? String, SearchFilter.albums.params)
        XCTAssertEqual(bodyJSON["query"] as? String, "prueba")
    }

    // MARK: - Helpers de payloads de búsqueda

    /// Envuelve filas en la estructura de respuesta de búsqueda.
    private func searchPayload(rows: [[String: Any]]) throws -> Data {
        let payload: [String: Any] = [
            "contents": [
                "tabbedSearchResultsRenderer": [
                    "tabs": [
                        ["tabRenderer": [
                            "content": [
                                "sectionListRenderer": [
                                    "contents": [
                                        ["itemSectionRenderer": [
                                            "contents": rows.map { ["musicResponsiveListItemRenderer": $0] }
                                        ]]
                                    ]
                                ]
                            ]
                        ]]
                    ]
                ]
            ]
        ]
        return try JSONSerialization.data(withJSONObject: payload)
    }

    // MARK: - Helpers

    private func makeSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AlbumStubURLProtocol.self]
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: configuration)
    }
}

private final class AlbumStubURLProtocolState: @unchecked Sendable {
    private let lock = NSLock()
    private var statusCode = 200
    private var body = Data()
    private var error: Error?
    private var recordedRequest: URLRequest?
    private var recordedBody: Data?

    func reset(statusCode: Int = 200, body: Data = Data(), error: Error? = nil) {
        lock.lock()
        defer { lock.unlock() }
        self.statusCode = statusCode
        self.body = body
        self.error = error
        recordedRequest = nil
        recordedBody = nil
    }

    func record(request: URLRequest, body: Data?) {
        lock.lock()
        defer { lock.unlock() }
        recordedRequest = request
        recordedBody = body
    }

    func snapshot() -> (statusCode: Int, body: Data, error: Error?) {
        lock.lock()
        defer { lock.unlock() }
        return (statusCode, body, error)
    }

    var lastRequest: URLRequest? {
        lock.lock()
        defer { lock.unlock() }
        return recordedRequest
    }

    var lastBody: Data? {
        lock.lock()
        defer { lock.unlock() }
        return recordedBody
    }
}

private final class AlbumStubURLProtocol: URLProtocol {
    static let state = AlbumStubURLProtocolState()
    static var lastRequest: URLRequest? { state.lastRequest }
    static var lastBody: Data? { state.lastBody }

    override class func canInit(with request: URLRequest) -> Bool {
        true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        Self.state.record(request: request, body: Self.bodyData(from: request))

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

    /// Lee el cuerpo de la petición en el momento de recibirla, tanto si
    /// URLSession lo entrega como `httpBody` directo como por stream.
    private static func bodyData(from request: URLRequest) -> Data? {
        if let body = request.httpBody {
            return body
        }
        guard let stream = request.httpBodyStream else { return nil }
        stream.open()
        defer { stream.close() }

        var data = Data()
        let bufferSize = 16 * 1024
        let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: bufferSize)
        defer { buffer.deallocate() }
        while stream.hasBytesAvailable {
            let read = stream.read(buffer, maxLength: bufferSize)
            if read <= 0 { break }
            data.append(buffer, count: read)
        }
        return data.isEmpty ? nil : data
    }
}