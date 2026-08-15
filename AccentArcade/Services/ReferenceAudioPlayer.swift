@preconcurrency import AVFAudio
import AccentArcadeCore
import Foundation

@MainActor
public final class ReferenceAudioPlayer {
    private let cache: any AudioCache
    private let releaseID: String
    private var player: AVAudioPlayer?

    public init(
        cache: any AudioCache,
        releaseID: String = "v1-ai"
    ) {
        self.cache = cache
        self.releaseID = releaseID
    }

    @discardableResult
    public func play(phraseID: String, coach: CoachVoice, slowly: Bool = false) async throws -> Bool {
        let variant: AudioPlaybackVariant = slowly ? .slow : .normal
        guard let url = try await cache.localURL(
            for: phraseID,
            coach: coach,
            variant: variant,
            releaseID: releaseID
        ) else { return false }
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback, mode: .spokenAudio)
        try session.setActive(true)
        let player = try AVAudioPlayer(contentsOf: url)
        player.prepareToPlay()
        player.play()
        self.player = player
        return true
    }

    public func stop() {
        player?.stop()
        player = nil
    }
}
