import AVFoundation
import Foundation
import os

/// Errores de usuario de MusicPhile. Todo error de red, de InnerTube o de
/// reproducción se traduce aquí antes de mostrarse en la interfaz.
public enum MusicphileError: Error, LocalizedError, Sendable, Equatable {
    case networkUnavailable
    case timeout
    case serviceUnavailable(statusCode: Int)
    case rateLimited
    case unexpectedResponse
    case noResults(query: String)
    case notPlayable(reason: String?)
    case noAudioStream
    case cipheredStream
    case playbackFailed

    private static let logger = Logger(subsystem: "com.musicphile", category: "errors")

    /// Punto único de conversión a `MusicphileError`. Registra el caso y el
    /// código original sin guardar URLs, cookies ni cuerpos de respuesta.
    public init(from error: Error, query: String = "") {
        if let existing = error as? MusicphileError {
            self = existing
        } else {
            self = Self.map(error, query: query)
        }
        Self.log(self, original: error)
    }

    public var userMessage: String {
        switch self {
        case .networkUnavailable:
            return "No hay conexión a internet."
        case .timeout:
            return "La conexión tardó demasiado. Inténtalo de nuevo."
        case .serviceUnavailable:
            return "El servicio de música no está disponible en este momento. Inténtalo más tarde."
        case .rateLimited:
            return "YouTube Music está recibiendo demasiadas solicitudes. Inténtalo de nuevo en unos minutos."
        case .unexpectedResponse:
            return "No pudimos interpretar la respuesta del servicio de música."
        case .noResults(let query):
            let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                return "No encontramos resultados para esa búsqueda."
            }
            return "No encontramos resultados para «\(trimmed)»."
        case .notPlayable:
            return "YouTube no permite reproducir esta pista."
        case .noAudioStream, .cipheredStream:
            return "No pudimos cargar el audio de esta pista."
        case .playbackFailed:
            return "No pudimos reproducir esta pista."
        }
    }

    public var errorDescription: String? {
        userMessage
    }

    public static func map(_ error: Error, query: String? = nil) -> MusicphileError {
        if let error = error as? MusicphileError {
            return error
        }
        if let error = error as? URLError {
            return map(urlError: error)
        }
        if let error = error as? InnerTubeError {
            return map(innerTubeError: error, query: query)
        }
        if let error = error as? NSError, error.domain == AVFoundationErrorDomain {
            return .playbackFailed
        }
        return .unexpectedResponse
    }

    private static func map(urlError: URLError) -> MusicphileError {
        switch urlError.code {
        case .notConnectedToInternet,
             .networkConnectionLost,
             .cannotFindHost,
             .cannotConnectToHost,
             .dnsLookupFailed,
             .dataNotAllowed,
             .internationalRoamingOff,
             .callIsActive,
             .secureConnectionFailed:
            return .networkUnavailable
        case .timedOut:
            return .timeout
        default:
            return .unexpectedResponse
        }
    }

    private static func map(innerTubeError: InnerTubeError, query: String?) -> MusicphileError {
        switch innerTubeError {
        case .http(let statusCode):
            if statusCode == 429 {
                return .rateLimited
            }
            if (500...599).contains(statusCode) {
                return .serviceUnavailable(statusCode: statusCode)
            }
            return .unexpectedResponse
        case .badJSON, .apiError:
            return .unexpectedResponse
        case .noResults:
            return .noResults(query: query ?? "")
        case .noStreamingData:
            return .unexpectedResponse
        case .cipheredStream:
            return .cipheredStream
        case .noAudioFormat:
            return .noAudioStream
        }
    }

    /// Registra el error con su caso y el código original. No incluye datos
    /// sensibles ni la URL completa.
    public func logged(originalCode: String? = nil, context: String = "") -> MusicphileError {
        Self.log(self, explicitCode: originalCode, context: context)
        return self
    }

    public func log(context: String = "") {
        Self.log(self, context: context)
    }

    private static func log(
        _ error: MusicphileError,
        original: Error? = nil,
        explicitCode: String? = nil,
        context: String = ""
    ) {
        let code = explicitCode ?? original.map(originalCode(for:)) ?? error.defaultCode
        logger.error(
            "Error case=\(error.caseName, privacy: .public) code=\(code, privacy: .public) context=\(context, privacy: .public)"
        )
    }

    private var caseName: String {
        switch self {
        case .networkUnavailable: return "networkUnavailable"
        case .timeout: return "timeout"
        case .serviceUnavailable(let statusCode): return "serviceUnavailable(\(statusCode))"
        case .rateLimited: return "rateLimited"
        case .unexpectedResponse: return "unexpectedResponse"
        case .noResults: return "noResults"
        case .notPlayable: return "notPlayable"
        case .noAudioStream: return "noAudioStream"
        case .cipheredStream: return "cipheredStream"
        case .playbackFailed: return "playbackFailed"
        }
    }

    private var defaultCode: String {
        switch self {
        case .serviceUnavailable(let statusCode):
            return "HTTP(\(statusCode))"
        default:
            return "none"
        }
    }

    private static func originalCode(for error: Error) -> String {
        if let urlError = error as? URLError {
            return "URLError(\(urlError.errorCode))"
        }
        if let innerTubeError = error as? InnerTubeError {
            switch innerTubeError {
            case .http(let statusCode):
                return "HTTP(\(statusCode))"
            case .badJSON:
                return "InnerTubeError.badJSON"
            case .apiError:
                return "InnerTubeError.apiError"
            case .noResults:
                return "InnerTubeError.noResults"
            case .noStreamingData:
                return "InnerTubeError.noStreamingData"
            case .cipheredStream:
                return "InnerTubeError.cipheredStream"
            case .noAudioFormat:
                return "InnerTubeError.noAudioFormat"
            }
        }
        if let musicphileError = error as? MusicphileError {
            return musicphileError.defaultCode
        }
        if let nsError = error as? NSError {
            return "\(nsError.domain)(\(nsError.code))"
        }
        return "none"
    }
}
