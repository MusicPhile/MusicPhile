import Foundation

public enum InnerTubeError: Error, LocalizedError, CustomStringConvertible, Sendable, Equatable {
    case http(Int)
    case badJSON
    case apiError(String)
    case noResults
    case noStreamingData
    case cipheredStream
    case noAudioFormat

    public var errorDescription: String? {
        switch self {
        case .http(let status):
            return "YouTube Music respondió con el código HTTP \(status)."
        case .badJSON:
            return "La respuesta de YouTube Music no es un JSON válido."
        case .apiError(let message):
            return "YouTube Music devolvió un error: \(message)"
        case .noResults:
            return "No se encontraron resultados para la búsqueda."
        case .noStreamingData:
            return "La respuesta de YouTube Music no contiene datos de streaming."
        case .cipheredStream:
            return "El stream de audio está cifrado (signatureCipher) y todavía no se puede reproducir."
        case .noAudioFormat:
            return "No hay ningún formato de audio MP4 disponible para esta pista."
        }
    }

    public var description: String {
        errorDescription ?? "Error desconocido de InnerTube."
    }
}

func findAll(key: String, in value: Any) -> [Any] {
    SearchParser.findAll(key: key, in: value)
}

func dig(_ value: Any?, _ path: [Any]) -> Any? {
    var current = value
    for key in path {
        if let k = key as? String, let dict = current as? [String: Any] {
            current = dict[k]
        } else if let i = key as? Int, let array = current as? [Any], array.indices.contains(i) {
            current = array[i]
        } else {
            return nil
        }
    }
    return current
}

func intValue(_ value: Any?) -> Int {
    if let int = value as? Int { return int }
    if let number = value as? NSNumber { return number.intValue }
    if let double = value as? Double { return Int(double) }
    if let string = value as? String, let int = Int(string) { return int }
    return 0
}

func doubleValue(_ value: Any?) -> Double? {
    if let number = value as? NSNumber { return number.doubleValue }
    if let string = value as? String { return Double(string) }
    return nil
}
