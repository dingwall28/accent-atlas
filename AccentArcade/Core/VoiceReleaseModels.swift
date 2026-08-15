import CryptoKit
import Foundation

public enum AudioPlaybackVariant: String, Codable, CaseIterable, Sendable {
    case normal
    case slow
}

public enum VoiceAssetSource: String, Codable, Sendable {
    case synthetic
    case human
}

public struct VoiceAssetRecord: Codable, Hashable, Sendable {
    public let coach: CoachVoice
    public let assetID: String
    public let variant: AudioPlaybackVariant
    public let voiceID: String
    public let bundledFileName: String
    public let remotePath: String
    public let sha256: String
    public let durationSeconds: Double
    public let sampleRateHz: Int
    public let channels: Int
    public let approved: Bool

    public init(
        coach: CoachVoice,
        assetID: String,
        variant: AudioPlaybackVariant,
        voiceID: String,
        bundledFileName: String,
        remotePath: String,
        sha256: String,
        durationSeconds: Double,
        sampleRateHz: Int,
        channels: Int,
        approved: Bool
    ) {
        self.coach = coach
        self.assetID = assetID
        self.variant = variant
        self.voiceID = voiceID
        self.bundledFileName = bundledFileName
        self.remotePath = remotePath
        self.sha256 = sha256
        self.durationSeconds = durationSeconds
        self.sampleRateHz = sampleRateHz
        self.channels = channels
        self.approved = approved
    }

    public var lookupKey: String {
        Self.lookupKey(coach: coach, assetID: assetID, variant: variant)
    }

    public static func lookupKey(
        coach: CoachVoice,
        assetID: String,
        variant: AudioPlaybackVariant
    ) -> String {
        "\(coach.rawValue)|\(assetID)|\(variant.rawValue)"
    }
}

public struct VoiceReleaseManifest: Codable, Sendable {
    public let schemaVersion: Int
    public let releaseID: String
    public let source: VoiceAssetSource
    public let provider: String
    public let model: String
    public let locale: String
    public let generatedAt: Date
    public let approvedAt: Date?
    public let approvedBy: String?
    public let approved: Bool
    public let assets: [VoiceAssetRecord]

    public init(
        schemaVersion: Int,
        releaseID: String,
        source: VoiceAssetSource,
        provider: String,
        model: String,
        locale: String,
        generatedAt: Date,
        approvedAt: Date?,
        approvedBy: String?,
        approved: Bool,
        assets: [VoiceAssetRecord]
    ) {
        self.schemaVersion = schemaVersion
        self.releaseID = releaseID
        self.source = source
        self.provider = provider
        self.model = model
        self.locale = locale
        self.generatedAt = generatedAt
        self.approvedAt = approvedAt
        self.approvedBy = approvedBy
        self.approved = approved
        self.assets = assets
    }

    public var assetIndex: [String: VoiceAssetRecord] {
        Dictionary(uniqueKeysWithValues: assets.map { ($0.lookupKey, $0) })
    }

    public func asset(
        coach: CoachVoice,
        assetID: String,
        variant: AudioPlaybackVariant
    ) -> VoiceAssetRecord? {
        guard approved else { return nil }
        let key = VoiceAssetRecord.lookupKey(coach: coach, assetID: assetID, variant: variant)
        guard let asset = assetIndex[key], asset.approved else { return nil }
        return asset
    }
}

public enum VoiceReleaseSignature {
    public static func verify(
        manifestData: Data,
        base64Signature: Data,
        base64PublicKey: String
    ) -> Bool {
        guard let publicKeyData = Data(base64Encoded: base64PublicKey),
              let signatureText = String(data: base64Signature, encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines),
              let signature = Data(base64Encoded: signatureText),
              let key = try? Curve25519.Signing.PublicKey(rawRepresentation: publicKeyData) else {
            return false
        }
        return key.isValidSignature(signature, for: manifestData)
    }
}

public extension Data {
    var accentArcadeSHA256: String {
        SHA256.hash(data: self).map { String(format: "%02x", $0) }.joined()
    }
}
