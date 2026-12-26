import AppKit
import Foundation
import ImageIO
import MediaPlayer

public enum PlaybackState: String, Sendable, Equatable {
    case playing
    case paused
    case idle
    case failed

    public func toggled() -> PlaybackState {
        switch self {
        case .playing:
            return .paused
        case .paused:
            return .playing
        case .idle, .failed:
            return self
        }
    }
}

public typealias NowPlayingState = PlaybackState

/// Construcción pura del diccionario de Now Playing para poder probarla sin
/// tocar `MPNowPlayingInfoCenter`.
public enum NowPlayingInfoBuilder {
    public static let maxArtworkDimension: CGFloat = 600

    public static func makeNowPlayingInfo(
        track: Track,
        state: PlaybackState,
        position: TimeInterval,
        duration: TimeInterval,
        artwork: MPMediaItemArtwork? = nil
    ) -> [String: Any] {
        guard state == .playing || state == .paused else { return [:] }

        var info: [String: Any] = [
            MPMediaItemPropertyTitle: track.title,
            MPMediaItemPropertyArtist: track.artist,
            MPMediaItemPropertyPlaybackDuration: max(0, duration),
            MPNowPlayingInfoPropertyElapsedPlaybackTime: max(0, position),
            MPNowPlayingInfoPropertyPlaybackRate: state == .playing ? 1.0 : 0.0
        ]
        if let artwork {
            info[MPMediaItemPropertyArtwork] = artwork
        }
        return info
    }

    /// Actualización parcial usada al pausar, reanudar o hacer seek.
    public static func makePositionUpdate(
        state: PlaybackState,
        position: TimeInterval
    ) -> [String: Any] {
        guard state == .playing || state == .paused else { return [:] }
        return [
            MPNowPlayingInfoPropertyElapsedPlaybackTime: max(0, position),
            MPNowPlayingInfoPropertyPlaybackRate: state == .playing ? 1.0 : 0.0
        ]
    }
}

@MainActor
public final class NowPlayingController {
    private weak var playback: PlaybackService?
    private let session: URLSession
    private var currentTrackID: String?
    private var currentArtwork: MPMediaItemArtwork?
    private var artworkTask: Task<Void, Never>?
    private var commandTokens: [Any] = []

    public init(playback: PlaybackService, session: URLSession = .shared) {
        self.playback = playback
        self.session = session
        configureRemoteCommands()
    }

    // MARK: - Estado

    /// Punto de entrada explícito desde `PlaybackService`.
    public func update(
        state: PlaybackState,
        position: TimeInterval? = nil,
        duration: TimeInterval? = nil
    ) {
        guard let playback else {
            clearNowPlaying()
            return
        }

        applyUpdate(
            state: state,
            track: playback.nowPlaying,
            position: position ?? playback.currentTime,
            duration: duration ?? playback.duration
        )
    }

    public func updateDuration(_ duration: TimeInterval) {
        guard currentTrackID != nil,
              var info = MPNowPlayingInfoCenter.default().nowPlayingInfo else {
            return
        }
        info[MPMediaItemPropertyPlaybackDuration] = max(0, duration)
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    private func applyUpdate(
        state: PlaybackState,
        track: Track?,
        position: TimeInterval,
        duration: TimeInterval
    ) {
        guard state == .playing || state == .paused, let track else {
            clearNowPlaying()
            return
        }

        let safePosition = max(0, position)
        let safeDuration = max(0, duration)
        let center = MPNowPlayingInfoCenter.default()

        if currentTrackID != track.id {
            currentTrackID = track.id
            currentArtwork = nil
            artworkTask?.cancel()
            artworkTask = nil

            center.playbackState = state == .playing ? .playing : .paused
            center.nowPlayingInfo = NowPlayingInfoBuilder.makeNowPlayingInfo(
                track: track,
                state: state,
                position: safePosition,
                duration: safeDuration,
                artwork: nil
            )
            requestArtwork(for: track)
        } else {
            let positionUpdate = NowPlayingInfoBuilder.makePositionUpdate(
                state: state,
                position: safePosition
            )
            center.playbackState = state == .playing ? .playing : .paused
            if var info = center.nowPlayingInfo {
                for (key, value) in positionUpdate {
                    info[key] = value
                }
                center.nowPlayingInfo = info
            } else {
                center.nowPlayingInfo = NowPlayingInfoBuilder.makeNowPlayingInfo(
                    track: track,
                    state: state,
                    position: safePosition,
                    duration: safeDuration,
                    artwork: currentArtwork
                )
            }
        }
    }

    private func clearNowPlaying() {
        currentTrackID = nil
        currentArtwork = nil
        artworkTask?.cancel()
        artworkTask = nil
        let center = MPNowPlayingInfoCenter.default()
        center.playbackState = .stopped
        center.nowPlayingInfo = nil
    }

    // MARK: - Portada

    private func requestArtwork(for track: Track) {
        guard let url = track.thumbnailURL else { return }

        let trackID = track.id
        let session = self.session
        artworkTask = Task { [weak self] in
            let data: Data
            do {
                let (received, response) = try await session.data(from: url)
                if let http = response as? HTTPURLResponse,
                   !(200..<300).contains(http.statusCode) {
                    return
                }
                data = received
            } catch {
                return
            }

            guard !Task.isCancelled,
                  let self,
                  self.currentTrackID == trackID,
                  let image = Self.resizedImage(
                      from: data,
                      maxDimension: NowPlayingInfoBuilder.maxArtworkDimension
                  ) else {
                return
            }

            let artwork = Self.makeArtwork(from: image)
            self.currentArtwork = artwork
            self.applyArtwork(artwork)
        }
    }

    nonisolated private static func makeArtwork(from image: NSImage) -> MPMediaItemArtwork {
        MPMediaItemArtwork(boundsSize: image.size) { _ in image }
    }

    private func applyArtwork(_ artwork: MPMediaItemArtwork) {
        guard currentTrackID != nil,
              var info = MPNowPlayingInfoCenter.default().nowPlayingInfo else {
            return
        }
        info[MPMediaItemPropertyArtwork] = artwork
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    nonisolated static func resizedImage(from data: Data, maxDimension: CGFloat) -> NSImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            return nil
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: Int(maxDimension)
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(
            source,
            0,
            options as CFDictionary
        ) else {
            return nil
        }
        return NSImage(
            cgImage: cgImage,
            size: NSSize(width: cgImage.width, height: cgImage.height)
        )
    }

    // MARK: - Comandos remotos

    private func configureRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()

        let unsupported: [MPRemoteCommand] = [
            center.stopCommand,
            center.enableLanguageOptionCommand,
            center.disableLanguageOptionCommand,
            center.changePlaybackRateCommand,
            center.changeRepeatModeCommand,
            center.changeShuffleModeCommand,
            center.skipForwardCommand,
            center.skipBackwardCommand,
            center.seekForwardCommand,
            center.seekBackwardCommand,
            center.ratingCommand,
            center.likeCommand,
            center.dislikeCommand,
            center.bookmarkCommand
        ]
        for command in unsupported {
            command.isEnabled = false
        }

        let supported: [MPRemoteCommand] = [
            center.playCommand,
            center.pauseCommand,
            center.togglePlayPauseCommand,
            center.nextTrackCommand,
            center.previousTrackCommand,
            center.changePlaybackPositionCommand
        ]
        for command in supported {
            command.removeTarget(nil)
            command.isEnabled = true
        }

        commandTokens.removeAll()
        commandTokens.append(center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.playback?.play() }
            return .success
        })
        commandTokens.append(center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.playback?.pause() }
            return .success
        })
        commandTokens.append(center.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.playback?.togglePlayPause() }
            return .success
        })
        commandTokens.append(center.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in await self?.playback?.next() }
            return .success
        })
        commandTokens.append(center.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in await self?.playback?.previous() }
            return .success
        })
        commandTokens.append(center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let positionEvent = event as? MPChangePlaybackPositionCommandEvent else {
                return .commandFailed
            }
            let position = positionEvent.positionTime
            Task { @MainActor in self?.playback?.seek(to: position) }
            return .success
        })
    }
}
