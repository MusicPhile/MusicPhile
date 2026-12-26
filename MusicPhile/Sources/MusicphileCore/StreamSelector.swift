import Foundation

struct SelectedAudioStream: Sendable {
    let url: URL
    let approxDuration: TimeInterval?
    let itag: Int?
}

enum StreamSelector {
    /// Elige el formato de audio MP4/AAC con mayor bitrate.
    static func bestAudioURL(from json: [String: Any]) throws -> URL {
        try bestAudioStream(from: json).url
    }

    static func bestAudioStream(from json: [String: Any]) throws -> SelectedAudioStream {
        try validatePlayability(of: json)

        guard let streaming = json["streamingData"] as? [String: Any] else {
            throw MusicphileError.unexpectedResponse.logged(
                originalCode: "missingStreamingData",
                context: "streamSelector"
            )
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
            throw MusicphileError.noAudioStream.logged(
                originalCode: "noAudioFormat",
                context: "streamSelector"
            )
        }

        var direct: [(url: URL, bitrate: Int, format: [String: Any])] = []
        var sawSignatureCipher = false

        for format in audioFormats {
            let bitrate = intValue(format["bitrate"])
            if let urlString = format["url"] as? String,
               !urlString.isEmpty,
               let url = URL(string: urlString) {
                direct.append((url, bitrate, format))
            } else if let cipher = format["signatureCipher"] as? String, !cipher.isEmpty {
                sawSignatureCipher = true
            }
        }

        if let best = direct.max(by: { $0.bitrate < $1.bitrate }) {
            let approxDuration = doubleValue(best.format["approxDurationMs"])
                .flatMap { $0.isFinite && $0 > 0 ? $0 / 1000 : nil }
            let itag = intValue(best.format["itag"])
            return SelectedAudioStream(
                url: best.url,
                approxDuration: approxDuration,
                itag: itag > 0 ? itag : nil
            )
        }

        if sawSignatureCipher {
            throw MusicphileError.cipheredStream.logged(
                originalCode: "signatureCipher",
                context: "streamSelector"
            )
        }

        throw MusicphileError.noAudioStream.logged(
            originalCode: "noAudioFormat",
            context: "streamSelector"
        )
    }

    private static func validatePlayability(of json: [String: Any]) throws {
        guard let playability = json["playabilityStatus"] as? [String: Any],
              let status = playability["status"] as? String,
              status != "OK" else {
            return
        }
        let rawReason = playability["reason"] as? String
        let reason = rawReason?.isEmpty == false ? rawReason : nil
        throw MusicphileError.notPlayable(reason: reason).logged(
            originalCode: "playabilityStatus=\(status)",
            context: "streamSelector"
        )
    }
}
