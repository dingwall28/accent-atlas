import AccentArcadeCore
import Foundation

struct VoiceReleaseCatalog: Sendable {
    static let bundledReleaseID = "v1-ai"
    static let publicKeyBase64 = "mDz0Iq/CO6GK5ZnMcPaJH4FKXVEDGr6wt0OLZcPLxS8="

    let manifest: VoiceReleaseManifest

    static func loadVerified(
        releaseID: String,
        bundle: Bundle = .main
    ) -> VoiceReleaseCatalog? {
        guard let manifestURL = bundle.url(
            forResource: "voice-release-\(releaseID)",
            withExtension: "json"
        ), let signatureURL = bundle.url(
            forResource: "voice-release-\(releaseID)",
            withExtension: "sig"
        ), let manifestData = try? Data(contentsOf: manifestURL),
           let signatureData = try? Data(contentsOf: signatureURL),
           VoiceReleaseSignature.verify(
               manifestData: manifestData,
               base64Signature: signatureData,
               base64PublicKey: publicKeyBase64
           ) else {
            return nil
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let manifest = try? decoder.decode(VoiceReleaseManifest.self, from: manifestData),
              manifest.schemaVersion == 1,
              manifest.releaseID == releaseID else {
            return nil
        }
        return VoiceReleaseCatalog(manifest: manifest)
    }

    func approvedAsset(
        phraseID: String,
        coach: CoachVoice,
        variant: AudioPlaybackVariant
    ) -> VoiceAssetRecord? {
        manifest.asset(coach: coach, assetID: phraseID, variant: variant)
    }

    func verifiedBundledURL(for asset: VoiceAssetRecord, bundle: Bundle = .main) -> URL? {
        let name = (asset.bundledFileName as NSString).deletingPathExtension
        let ext = (asset.bundledFileName as NSString).pathExtension
        guard let url = bundle.url(forResource: name, withExtension: ext),
              let data = try? Data(contentsOf: url, options: .mappedIfSafe),
              data.accentArcadeSHA256 == asset.sha256 else {
            return nil
        }
        return url
    }

    /// Allows generated audio to be auditioned in a locally signed Personal Team build before
    /// the dialect-review and provider-QA release gates have approved a signed manifest.
    /// This code is compiled out of a production App Store build.
    static func previewBundledURL(
        phraseID: String,
        coach: CoachVoice,
        variant: AudioPlaybackVariant,
        releaseID: String,
        bundle: Bundle = .main
    ) -> URL? {
        #if DEBUG || PERSONAL_TEAM_BUILD
        let fileName = "\(releaseID)-\(coach.rawValue)-\(phraseID)-\(variant.rawValue)"
        return bundle.url(
            forResource: fileName,
            withExtension: "m4a",
            subdirectory: "VoiceReleases/\(releaseID)"
        ) ?? bundle.url(forResource: fileName, withExtension: "m4a")
        #else
        return nil
        #endif
    }
}
