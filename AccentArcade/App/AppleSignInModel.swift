import AuthenticationServices
import CryptoKit
import Foundation
import Observation
import Security

@MainActor
@Observable
final class AppleSignInModel {
    private var currentNonce: String?

    func prepare(_ request: ASAuthorizationAppleIDRequest) {
        let nonce = Self.randomNonceString()
        currentNonce = nonce
        request.requestedScopes = [.fullName, .email]
        request.nonce = Self.sha256(nonce)
    }

    func prepareDeletion(_ request: ASAuthorizationAppleIDRequest) {
        let nonce = Self.randomNonceString()
        currentNonce = nonce
        request.requestedScopes = []
        request.nonce = Self.sha256(nonce)
    }

    func complete(_ result: Result<ASAuthorization, Error>, appModel: AppModel) async {
        do {
            let authorization = try result.get()
            guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
                  let tokenData = credential.identityToken,
                  let token = String(data: tokenData, encoding: .utf8),
                  let nonce = currentNonce else {
                throw ServiceError.invalidResponse
            }
            await appModel.acceptAppleSignIn(
                identityToken: token,
                rawNonce: nonce,
                fullName: credential.fullName
            )
        } catch let error as ASAuthorizationError where error.code == .canceled {
            // Cancellation is intentional and should not present an error.
        } catch {
            appModel.presentedError = error.localizedDescription
        }
        currentNonce = nil
    }

    func completeDeletion(
        _ result: Result<ASAuthorization, Error>,
        appModel: AppModel
    ) async -> Bool {
        do {
            let authorization = try result.get()
            guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
                  let tokenData = credential.identityToken,
                  let identityToken = String(data: tokenData, encoding: .utf8),
                  let codeData = credential.authorizationCode,
                  let authorizationCode = String(data: codeData, encoding: .utf8),
                  let rawNonce = currentNonce else {
                throw ServiceError.invalidResponse
            }
            await appModel.deleteAccount(
                appleCredential: AppleDeletionCredential(
                    identityToken: identityToken,
                    rawNonce: rawNonce,
                    authorizationCode: authorizationCode,
                    fullName: credential.fullName
                )
            )
            currentNonce = nil
            return appModel.presentedError == nil
        } catch let error as ASAuthorizationError where error.code == .canceled {
            currentNonce = nil
            return false
        } catch {
            appModel.presentedError = error.localizedDescription
            currentNonce = nil
            return false
        }
    }

    private static func sha256(_ input: String) -> String {
        SHA256.hash(data: Data(input.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private static func randomNonceString(length: Int = 32) -> String {
        precondition(length > 0)
        let charset = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._")
        var result = ""
        var remaining = length

        while remaining > 0 {
            var random: UInt8 = 0
            guard SecRandomCopyBytes(kSecRandomDefault, 1, &random) == errSecSuccess else {
                fatalError("Unable to generate a secure Sign in with Apple nonce.")
            }
            if random < charset.count * (256 / charset.count) {
                result.append(charset[Int(random) % charset.count])
                remaining -= 1
            }
        }
        return result
    }
}
