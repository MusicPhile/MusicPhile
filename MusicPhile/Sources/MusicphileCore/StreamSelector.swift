import Foundation

enum StreamSelector {
    /// Elige el formato de audio MP4/AAC con mayor bitrate.
    static func bestAudioURL(from json: [String: Any]) throws -> URL {
        guard let streaming = json["streamingData"] as? [String: Any] else {
            throw InnerTubeError.noStreamingData
        }

        var formats: [[String: Any]] = []
        if let adaptive = streaming["adaptiveFormats"] as? [[String: Any]] {
            formats.append(contentsOf: adaptive)
        }
        if let progressive = streaming["formats"] as? [[String: Any]] {
            formats.append(contentsOf: progressive)
        }

        let audioFormats = formats.filter {
            guard let mimeType = $0["mimeType"] as? String else { return false }
            return mimeType.hasPrefix("audio/mp4")
        }

        guard !audioFormats.isEmpty else {
            throw InnerTubeError.noAudioFormat
        }

        var direct: [(url: URL, bitrate: Int)] = []
        var sawSignatureCipher = false

        for format in audioFormats {
            let bitrate = intValue(format["bitrate"])
            if let urlString = format["url"] as? String,
               !urlString.isEmpty,
               let url = URL(string: urlString) {
                direct.append((url, bitrate))
            } else if let cipher = format["signatureCipher"] as? String, !cipher.isEmpty {
                sawSignatureCipher = true
            }
        }

        if let best = direct.max(by: { $0.bitrate < $1.bitrate }) {
            return best.url
        }

        if sawSignatureCipher {
            throw InnerTubeError.cipheredStream
        }

        throw InnerTubeError.noAudioFormat
    }
}
