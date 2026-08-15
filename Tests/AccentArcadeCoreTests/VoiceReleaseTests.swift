import CryptoKit
import XCTest
@testable import AccentArcadeCore

final class VoiceReleaseTests: XCTestCase {
    func testCheckedInReleaseManifestHasValidSignature() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let resources = root.appendingPathComponent("AccentArcade/Resources")
        let manifest = try Data(contentsOf: resources.appendingPathComponent("voice-release-v1-ai.json"))
        let signature = try Data(contentsOf: resources.appendingPathComponent("voice-release-v1-ai.sig"))
        let publicKey = try String(
            contentsOf: root.appendingPathComponent("Content/voice-release-public-key.txt"),
            encoding: .utf8
        ).trimmingCharacters(in: .whitespacesAndNewlines)

        XCTAssertTrue(
            VoiceReleaseSignature.verify(
                manifestData: manifest,
                base64Signature: signature,
                base64PublicKey: publicKey
            )
        )
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let release = try decoder.decode(VoiceReleaseManifest.self, from: manifest)
        XCTAssertEqual(release.releaseID, "v1-ai")
        if release.approved {
            XCTAssertEqual(release.assets.count, 742)
            XCTAssertTrue(release.assets.allSatisfy(\.approved))
        } else {
            XCTAssertTrue(release.assets.isEmpty)
        }
    }

    func testSignatureVerificationAcceptsOnlyUntamperedManifest() throws {
        let privateKey = Curve25519.Signing.PrivateKey()
        let manifest = Data("{\"releaseID\":\"v1-ai\"}".utf8)
        let signature = try privateKey.signature(for: manifest).base64EncodedString()
        let publicKey = privateKey.publicKey.rawRepresentation.base64EncodedString()

        XCTAssertTrue(
            VoiceReleaseSignature.verify(
                manifestData: manifest,
                base64Signature: Data(signature.utf8),
                base64PublicKey: publicKey
            )
        )
        XCTAssertFalse(
            VoiceReleaseSignature.verify(
                manifestData: Data("changed".utf8),
                base64Signature: Data(signature.utf8),
                base64PublicKey: publicKey
            )
        )
    }

    func testManifestReturnsOnlyApprovedAssetsFromApprovedRelease() {
        let record = VoiceAssetRecord(
            coach: .evelyn,
            assetID: "phrase-1",
            variant: .normal,
            voiceID: "voice",
            bundledFileName: "phrase.m4a",
            remotePath: "voice-releases/v1-ai/evelyn/phrase-1/normal.m4a",
            sha256: String(repeating: "a", count: 64),
            durationSeconds: 1,
            sampleRateHz: 24_000,
            channels: 1,
            approved: true
        )
        let pending = manifest(approved: false, asset: record)
        let approved = manifest(approved: true, asset: record)

        XCTAssertNil(pending.asset(coach: .evelyn, assetID: "phrase-1", variant: .normal))
        XCTAssertEqual(
            approved.asset(coach: .evelyn, assetID: "phrase-1", variant: .normal),
            record
        )
        XCTAssertNil(approved.asset(coach: .evelyn, assetID: "phrase-1", variant: .slow))
    }

    func testSHA256UsesLowercaseHex() {
        XCTAssertEqual(
            Data("Accent Arcade".utf8).accentArcadeSHA256,
            "4fc3d6a4025036f63ca38f72554757bc4de6c8a2241227d88969d3c7b897d2a2"
        )
    }

    private func manifest(approved: Bool, asset: VoiceAssetRecord) -> VoiceReleaseManifest {
        VoiceReleaseManifest(
            schemaVersion: 1,
            releaseID: "v1-ai",
            source: .synthetic,
            provider: "test",
            model: "test",
            locale: "en-GB",
            generatedAt: Date(timeIntervalSince1970: 0),
            approvedAt: approved ? Date(timeIntervalSince1970: 1) : nil,
            approvedBy: approved ? "Reviewer" : nil,
            approved: approved,
            assets: [asset]
        )
    }
}
