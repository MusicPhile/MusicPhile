import AVFoundation
import Observation

@MainActor
@Observable
public final class PlaybackService {
    public private(set) var nowPlaying: Track?
    public private(set) var isPlaying = false
    public private(set) var status = "Listo"

    private let client: InnerTubeClient
    private let player = AVPlayer()

    public init(client: InnerTubeClient) {
        self.client = client
    }

    public func play(_ track: Track) async {
        nowPlaying = track
        status = "Resolviendo audio…"
        do {
            let url = try await client.streamURL(for: track.id)
            player.replaceCurrentItem(with: AVPlayerItem(url: url))
            player.play()
            isPlaying = true
            status = "Reproduciendo"
        } catch {
            isPlaying = false
            status = "Error al resolver: \(error.localizedDescription)"
        }
    }

    public func togglePlayPause() {
        if isPlaying { player.pause() } else { player.play() }
        isPlaying.toggle()
    }
}
