import Foundation
import os

public struct ClientProfile: Sendable {
    public let clientName: String
    public let clientVersion: String
    public let userAgent: String
    public let hl: String
    public let gl: String
    public let clientNameNumeric: Int?
    public let extraContext: [String: String]

    public init(
        clientName: String,
        clientVersion: String,
        userAgent: String,
        hl: String = "es",
        gl: String = "GT",
        clientNameNumeric: Int? = nil,
        extraContext: [String: String] = [:]
    ) {
        self.clientName = clientName
        self.clientVersion = clientVersion
        self.userAgent = userAgent
        self.hl = hl
        self.gl = gl
        self.clientNameNumeric = clientNameNumeric
        self.extraContext = extraContext
    }

    /// Perfil de búsqueda verificado contra music.youtube.com el 25/12/2026.
    public static let webRemix = ClientProfile(
        clientName: "WEB_REMIX",
        clientVersion: "1.20261213.16.00",
        userAgent: "Mozilla/5.0 (Macintosh; Intel Mac OS X 15_0) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15",
        hl: "es",
        gl: "GT",
        clientNameNumeric: 67
    )

    /// Perfil de player verificado contra music.youtube.com el 25/12/2026.
    /// Devuelve URLs directas de audio/mp4 sin signatureCipher.
    public static let iosProducer = ClientProfile(
        clientName: "IOS_PRODUCER",
        clientVersion: "0.147.945",
        userAgent: "com.google.ios.youtubeproducer/0.147.945 (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)",
        hl: "es",
        gl: "US",
        clientNameNumeric: 92,
        extraContext: [
            "deviceMake": "Apple",
            "deviceModel": "iPhone16,2",
            "osName": "iPhone",
            "osVersion": "18.3.2.22D82",
            "userAgent": "com.google.ios.youtubeproducer/0.147.945 (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)"
        ]
    )
}

public struct ResolvedAudioStream: Sendable {
    public let url: URL
    public let duration: TimeInterval?
    public let itag: Int?

    public init(url: URL, duration: TimeInterval?, itag: Int?) {
        self.url = url
        self.duration = duration
        self.itag = itag
    }
}

public actor InnerTubeClient {
    private static let logger = Logger(subsystem: "com.musicphile", category: "innertube")

    private let session: URLSession
    private let profile: ClientProfile
    private let playerProfile: ClientProfile
    private let debugLogging: Bool
    private let base = URL(string: "https://music.youtube.com/youtubei/v1")!

    public init(
        profile: ClientProfile = .webRemix,
        session: URLSession = .shared,
        playerProfile: ClientProfile = .iosProducer,
        debugLogging: Bool? = nil
    ) {
        self.profile = profile
        self.session = session
        self.playerProfile = playerProfile
        #if DEBUG
        self.debugLogging = debugLogging ?? true
        #else
        self.debugLogging = debugLogging ?? false
        #endif
    }

    /// Busca y clasifica los resultados por tipo (canción/álbum/playlist).
    ///
    /// - Parameter filter: filtro opcional; `nil` o `.all` es la búsqueda
    ///   completa. Los `params` de cada filtro son valores reales documentados
    ///   en docs/innertube.md.
    /// - Con filtro activo, una lista vacía es un resultado válido (la
    ///   interfaz muestra «No encontramos <tipo>…»); sin filtro se mantiene
    ///   el comportamiento de lanzar `.noResults`.
    public func search(
        _ query: String,
        filter: SearchFilter? = nil
    ) async throws -> (items: [SearchItem], skipped: Int) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw MusicphileError.noResults(query: trimmed).logged(
                originalCode: "emptyQuery",
                context: "search"
            )
        }

        do {
            var body: [String: Any] = ["query": trimmed]
            if let params = filter?.params {
                body["params"] = params
            }
            let json: [String: Any]
            do {
                json = try await post("search", body: body, using: profile)
            } catch let error as InnerTubeError {
                // El WAF de Google puede devolver 403 en `/search` por IPv6
                // mientras `/browse` y `/player` responden 200. La página web
                // de búsqueda sí responde y trae el mismo JSON en initialData.
                guard case .http(403) = error else { throw error }
                Self.logger.info("InnerTube /search devolvió 403; se usa la página web de búsqueda.")
                json = try await searchWebFallback(query: trimmed, filter: filter, profile: profile)
            }
            return try SearchParser.itemsResult(
                from: json,
                query: trimmed,
                allowEmpty: filter != nil
            )
        } catch {
            throw mappedError(error)
        }
    }

    /// Fallback de búsqueda por la página web de YouTube Music. No usa
    /// cookies, tokens ni WebView: extrae el JSON `contents` embebido en
    /// `YTMUSIC_INITIAL_DATA`, que tiene la misma forma que devuelve `/search`.
    private nonisolated func searchWebFallback(
        query: String,
        filter: SearchFilter?,
        profile: ClientProfile
    ) async throws -> [String: Any] {
        guard var components = URLComponents(string: "https://music.youtube.com/search") else {
            throw InnerTubeError.apiError("URL de búsqueda no válida.")
        }
        var queryItems = [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "hl", value: profile.hl),
            URLQueryItem(name: "gl", value: profile.gl)
        ]
        if let params = filter?.params {
            queryItems.append(URLQueryItem(name: "params", value: params))
        }
        components.queryItems = queryItems
        guard let url = components.url else {
            throw InnerTubeError.apiError("URL de búsqueda no válida.")
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue(profile.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue(
            "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
            forHTTPHeaderField: "Accept"
        )
        request.setValue("https://music.youtube.com/", forHTTPHeaderField: "Referer")

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw InnerTubeError.apiError("La respuesta no es HTTP.")
        }
        Self.logger.info(
            "InnerTube GET /search (web) HTTP \(http.statusCode, privacy: .public), \(data.count, privacy: .public) bytes"
        )
        guard (200..<300).contains(http.statusCode) else {
            throw InnerTubeError.http(http.statusCode)
        }
        guard let initialData = Self.extractSearchInitialData(from: data),
              let json = try? JSONSerialization.jsonObject(with: initialData) as? [String: Any] else {
            throw InnerTubeError.badJSON
        }
        return json
    }

    /// Busca la entrada `path: '/search'` (escapada como `\/search` en el JS)
    /// y decodifica el literal de comillas simples de `data`.
    private nonisolated static func extractSearchInitialData(from htmlData: Data) -> Data? {
        let escapedMarker = Data("path: '\\/search'".utf8)
        let plainMarker = Data("path: '/search'".utf8)
        guard let pathRange = htmlData.range(of: escapedMarker) ?? htmlData.range(of: plainMarker) else {
            return nil
        }
        let afterPath = htmlData[pathRange.upperBound...]
        guard let dataRange = afterPath.range(of: Data("data: '".utf8)) else {
            return nil
        }
        return decodeJSStringBytes(from: htmlData, start: dataRange.upperBound)
    }

    private nonisolated static func decodeJSStringBytes(
        from data: Data,
        start: Data.Index
    ) -> Data? {
        var result = Data()
        result.reserveCapacity(256_000)
        var index = start
        while index < data.endIndex {
            let byte = data[index]
            if byte == 0x27 { // comilla simple de cierre
                return result
            }
            if byte != 0x5C { // barra invertida
                result.append(byte)
                index += 1
                continue
            }
            index += 1
            guard index < data.endIndex else { return nil }
            let escape = data[index]
            index += 1
            switch escape {
            case 0x27: result.append(0x27) // \'
            case 0x22: result.append(0x22) // \"
            case 0x5C: result.append(0x5C) // \\
            case 0x2F: result.append(0x2F) // \/
            case 0x62: result.append(0x08) // \b
            case 0x66: result.append(0x0C) // \f
            case 0x6E: result.append(0x0A) // \n
            case 0x72: result.append(0x0D) // \r
            case 0x74: result.append(0x09) // \t
            case 0x76: result.append(0x0B) // \v
            case 0x78: // \xNN
                guard let value = readHexDigits(from: data, index: &index, count: 2) else {
                    return nil
                }
                result.append(UInt8(value))
            case 0x75: // \uNNNN
                guard var scalarValue = readHexDigits(from: data, index: &index, count: 4) else {
                    return nil
                }
                if (0xD800...0xDBFF).contains(scalarValue) {
                    guard index + 1 < data.endIndex,
                          data[index] == 0x5C,
                          data[index + 1] == 0x75 else {
                        return nil
                    }
                    index += 2
                    guard let low = readHexDigits(from: data, index: &index, count: 4),
                          (0xDC00...0xDFFF).contains(low) else {
                        return nil
                    }
                    scalarValue = 0x10000 + ((scalarValue - 0xD800) << 10) + (low - 0xDC00)
                }
                guard let scalar = UnicodeScalar(scalarValue) else { return nil }
                result.append(contentsOf: String(scalar).utf8)
            default:
                result.append(escape)
            }
        }
        return nil
    }

    private nonisolated static func readHexDigits(
        from data: Data,
        index: inout Data.Index,
        count: Int
    ) -> UInt32? {
        var value: UInt32 = 0
        for _ in 0..<count {
            guard index < data.endIndex else { return nil }
            let byte = data[index]
            let digit: UInt32
            switch byte {
            case 0x30...0x39: digit = UInt32(byte - 0x30)
            case 0x41...0x46: digit = UInt32(byte - 0x41 + 10)
            case 0x61...0x66: digit = UInt32(byte - 0x61 + 10)
            default: return nil
            }
            value = (value << 4) | digit
            index += 1
        }
        return value
    }

    /// Carga un catálogo vía `/browse` (p. ej. un álbum con `browseId`
    /// «MPREb_...», verificado en docs/innertube.md). Devuelve la respuesta
    /// cruda; el parseo corresponde a `AlbumParser`.
    ///
    /// Es `nonisolated` porque `[String: Any]` no es `Sendable` y el valor
    /// debe poder llegar al llamador: `post` y `mappedError` tampoco tocan
    /// estado mutable del actor (sólo `let` de tipos `Sendable`), así que
    /// la respuesta se construye fuera de su dominio de aislamiento.
    public nonisolated func browseAlbum(browseId: String) async throws -> [String: Any] {
        let trimmed = browseId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw MusicphileError.unexpectedResponse.logged(
                originalCode: "emptyBrowseId",
                context: "browseAlbum"
            )
        }

        do {
            return try await post("browse", body: ["browseId": trimmed], using: profile)
        } catch {
            throw mappedError(error)
        }
    }

    /// Abre la página de discografía completa de un artista (p. ej. el destino
    /// del botón «Más» del estante «Álbumes»).
    ///
    /// - Parameters:
    ///   - browseId: identificador de navegación del destino de discografía.
    ///   - params: parámetros de navegación asociados a ese destino.
    public nonisolated func browseArtistAlbums(browseId: String, params: String) async throws -> [String: Any] {
        let trimmed = browseId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw MusicphileError.unexpectedResponse.logged(
                originalCode: "emptyBrowseId",
                context: "browseArtistAlbums"
            )
        }

        do {
            return try await post("browse", body: ["browseId": trimmed, "params": params], using: profile)
        } catch {
            throw mappedError(error)
        }
    }

    public func resolveStream(for videoId: String) async throws -> ResolvedAudioStream {
        do {
            let json = try await post("player", body: [
                "videoId": videoId,
                "contentCheckOk": true,
                "racyCheckOk": true
            ], using: playerProfile)
            return try Self.resolvedStream(from: json)
        } catch {
            throw mappedError(error)
        }
    }

    public func streamURL(for videoId: String) async throws -> URL {
        try await resolveStream(for: videoId).url
    }

    /// La duración de `/player` coincide con la del contenedor MP4; AVPlayer puede inflar la de estos MP4 fragmentados.
    static func resolvedStream(from json: [String: Any]) throws -> ResolvedAudioStream {
        let selected = try StreamSelector.bestAudioStream(from: json)
        let videoDetails = json["videoDetails"] as? [String: Any]
        let lengthSeconds = doubleValue(videoDetails?["lengthSeconds"])
            .flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
        let approxDuration = selected.approxDuration
            .flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
        return ResolvedAudioStream(
            url: selected.url,
            duration: approxDuration ?? lengthSeconds,
            itag: selected.itag
        )
    }

    public func radio(for videoId: String) async throws -> [Track] {
        let trimmed = videoId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw MusicphileError.noResults(query: trimmed).logged(
                originalCode: "emptyVideoId",
                context: "radio"
            )
        }

        do {
            let json = try await post("next", body: [
                "videoId": trimmed,
                "playlistId": "RDAMVM\(trimmed)",
                "isAudioOnly": true
            ], using: profile)
            let tracks = SearchParser.radioTracks(from: json)
            guard !tracks.isEmpty else {
                throw MusicphileError.noResults(query: trimmed).logged(
                    originalCode: "emptyRadio",
                    context: "radio"
                )
            }
            return tracks
        } catch {
            throw mappedError(error)
        }
    }

    /// Traduce cualquier fallo público a `MusicphileError`. La cancelación se
    /// propaga como `CancellationError` para que la interfaz no muestre un error.
    /// No usa estado mutable del actor, por eso puede ser `nonisolated`.
    private nonisolated func mappedError(_ error: Error) -> any Error {
        if Task.isCancelled || error is CancellationError {
            return CancellationError()
        }
        if let urlError = error as? URLError, urlError.code == .cancelled {
            return CancellationError()
        }
        if let musicphileError = error as? MusicphileError {
            return musicphileError
        }
        return MusicphileError(from: error)
    }

    /// Ejecuta un POST contra InnerTube y devuelve el JSON decodeado.
    /// Sólo usa `let` inmutables de tipos `Sendable` (`session`, `profile`,
    /// `base`, `debugLogging`), por eso es `nonisolated`: el resultado puede
    /// entregarse a dominios de llamada no aislados sin violar Sendable.
    private nonisolated func post(_ endpoint: String, body: [String: Any], using profile: ClientProfile) async throws -> [String: Any] {
        var payload = body
        var client: [String: Any] = [
            "clientName": profile.clientName,
            "clientVersion": profile.clientVersion,
            "hl": profile.hl,
            "gl": profile.gl
        ]
        for (key, value) in profile.extraContext {
            client[key] = value
        }
        payload["context"] = ["client": client]

        var request = URLRequest(url: base.appendingPathComponent(endpoint))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(profile.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("https://music.youtube.com", forHTTPHeaderField: "Origin")
        request.setValue("https://music.youtube.com/", forHTTPHeaderField: "Referer")
        if let numericId = profile.clientNameNumeric {
            request.setValue(String(numericId), forHTTPHeaderField: "X-Youtube-Client-Name")
        }
        request.setValue(profile.clientVersion, forHTTPHeaderField: "X-Youtube-Client-Version")
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw InnerTubeError.apiError("La respuesta no es HTTP.")
        }

        let status = http.statusCode
        Self.logger.info("InnerTube POST /\(endpoint, privacy: .public) HTTP \(status, privacy: .public), \(data.count, privacy: .public) bytes")

        guard (200..<300).contains(status) else {
            if let apiMessage = Self.extractErrorMessage(from: data) {
                Self.logger.error("InnerTube /\(endpoint, privacy: .public) HTTP \(status, privacy: .public): \(apiMessage, privacy: .public)")
            }
            throw InnerTubeError.http(status)
        }

        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            if debugLogging {
                let prefix = Self.redactedPrefix(of: data, maxCharacters: 300)
                Self.logger.error("InnerTube /\(endpoint, privacy: .public) respuesta no JSON; primeros 300 caracteres: \(prefix, privacy: .public)")
            }
            throw InnerTubeError.badJSON
        }

        if let error = json["error"] {
            let message = Self.message(from: error)
            Self.logger.error("InnerTube /\(endpoint, privacy: .public) error de API: \(message, privacy: .public)")
            throw InnerTubeError.apiError(message)
        }

        if debugLogging {
            Self.logger.debug("InnerTube /\(endpoint, privacy: .public) JSON válido de \(data.count, privacy: .public) bytes")
        }

        return json
    }

    private static func extractErrorMessage(from data: Data) -> String? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let error = json["error"] else {
            return nil
        }
        return message(from: error)
    }

    private static func message(from error: Any) -> String {
        if let text = error as? String {
            return text
        }
        if let dictionary = error as? [String: Any] {
            if let message = dictionary["message"] as? String, !message.isEmpty {
                return message
            }
            if let errors = dictionary["errors"] as? [[String: Any]],
               let first = errors.first,
               let message = first["message"] as? String,
               !message.isEmpty {
                return message
            }
            return "Error sin mensaje"
        }
        return "Error desconocido"
    }

    private static func redactedPrefix(of data: Data, maxCharacters: Int) -> String {
        let raw = String(decoding: data.prefix(maxCharacters * 4), as: UTF8.self)
        let prefix = String(raw.prefix(maxCharacters))
        let pattern = #"(?i)("(?:[^"]*(?:cookie|visitor|token|session|account|auth)[^"]*)"\s*:\s*)"[^"]*""#
        if let regex = try? NSRegularExpression(pattern: pattern) {
            let range = NSRange(prefix.startIndex..<prefix.endIndex, in: prefix)
            return regex.stringByReplacingMatches(in: prefix, range: range, withTemplate: "$1\"[REDACTADO]\"")
        }
        return prefix
    }
}
