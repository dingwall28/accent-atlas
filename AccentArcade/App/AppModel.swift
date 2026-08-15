import AccentArcadeCore
import Foundation
import Observation

public enum AppPhase: Equatable {
    case loading
    case signIn
    case profileSetup
    case ready
}

@MainActor
@Observable
public final class AppModel {
    public private(set) var phase: AppPhase = .loading
    public private(set) var session: AuthSession?
    public var profile: UserProfile?
    public private(set) var course: CourseManifest?
    public private(set) var progress: [String: ProgressRecord] = [:]
    public private(set) var friends: [FriendSummary] = []
    public private(set) var challenges: [Challenge] = []
    public var presentedError: String?
    public private(set) var isBusy = false

    public let services: AppServices

    public init(services: AppServices) {
        self.services = services
    }

    public var isLive: Bool { services.isLive }

    public func bootstrap() async {
        phase = .loading
        do {
            course = try await services.lessons.course()
            session = await services.auth.restoreSession()
            guard let session else {
                phase = .signIn
                return
            }
            try await loadUserState(userID: session.userID)
        } catch {
            presentedError = error.localizedDescription
            phase = session == nil ? .signIn : .profileSetup
        }
    }

    public func acceptAppleSignIn(
        identityToken: String,
        rawNonce: String,
        fullName: PersonNameComponents?
    ) async {
        await perform {
            let session = try await self.services.auth.signInWithApple(
                identityToken: identityToken,
                rawNonce: rawNonce,
                fullName: fullName
            )
            self.session = session
            try await self.loadUserState(userID: session.userID)
        }
    }

    #if DEBUG || PERSONAL_TEAM_BUILD
    public func previewSignIn() async {
        guard let auth = services.auth as? FixtureAuthService else { return }
        let session = auth.previewSignIn()
        self.session = session
        do {
            try await loadUserState(userID: session.userID)
        } catch {
            presentedError = error.localizedDescription
        }
    }
    #endif

    public func createProfile(username: String, coach: CoachVoice, setting: LessonSetting) async {
        guard let session else { return }
        let normalized = username
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        guard normalized.range(of: "^[a-z0-9_]{3,20}$", options: .regularExpression) != nil else {
            presentedError = "Use 3–20 lowercase letters, numbers, or underscores."
            return
        }

        await perform {
            self.profile = try await self.services.progress.createProfile(
                userID: session.userID,
                draft: ProfileDraft(username: normalized, coach: coach, setting: setting)
            )
            self.progress = try await self.services.progress.loadProgress(userID: session.userID)
            await self.refreshSocial()
            self.phase = .ready
        }
    }

    public func refreshSocial() async {
        guard let session else { return }
        do {
            friends = try await services.friends.friends(userID: session.userID)
            challenges = try await services.challenges.challenges(userID: session.userID)
        } catch {
            presentedError = error.localizedDescription
        }
    }

    public func refreshProgress() async {
        guard let session else { return }
        do {
            progress = try await services.progress.loadProgress(userID: session.userID)
            profile = try await services.progress.loadProfile(userID: session.userID) ?? profile
        } catch {
            presentedError = error.localizedDescription
        }
    }

    public func recordFixtureMastery(lessonID: String, result: AssessmentResult) async {
        guard let session else { return }
        do {
            try await services.progress.saveFixtureMastery(
                userID: session.userID,
                lessonID: lessonID,
                result: result
            )
            await refreshProgress()
        } catch {
            presentedError = error.localizedDescription
        }
    }

    public func sendFriendRequest(query: String) async {
        guard let session else { return }
        await perform {
            try await self.services.friends.sendRequest(
                userID: session.userID,
                usernameOrInviteCode: query
            )
            self.friends = try await self.services.friends.friends(userID: session.userID)
        }
    }

    public func respondToFriendRequest(id: String, accept: Bool) async {
        guard let session else { return }
        await perform {
            try await self.services.friends.respond(
                userID: session.userID,
                requestID: id,
                accept: accept
            )
            self.friends = try await self.services.friends.friends(userID: session.userID)
        }
    }

    public func createChallenge(friendID: String) async {
        guard let session else { return }
        await perform {
            _ = try await self.services.challenges.create(
                userID: session.userID,
                friendID: friendID,
                packID: "starter-five"
            )
            self.challenges = try await self.services.challenges.challenges(userID: session.userID)
        }
    }

    public func removeFriend(friendID: String) async {
        guard let session else { return }
        await perform {
            try await self.services.friends.remove(userID: session.userID, friendID: friendID)
            self.friends = try await self.services.friends.friends(userID: session.userID)
        }
    }

    public func blockFriend(friendID: String) async {
        guard let session else { return }
        await perform {
            try await self.services.friends.block(userID: session.userID, targetID: friendID)
            self.friends = try await self.services.friends.friends(userID: session.userID)
        }
    }

    public func reportUsername(friendID: String) async {
        guard let session else { return }
        await perform {
            try await self.services.friends.report(
                userID: session.userID,
                targetID: friendID,
                reason: "Inappropriate username"
            )
        }
    }

    public func signOut() async {
        await perform {
            try await self.services.auth.signOut()
            self.resetToSignIn()
        }
    }

    public func deleteAccount(appleCredential: AppleDeletionCredential? = nil) async {
        await perform {
            try await self.services.auth.deleteAccount(appleCredential: appleCredential)
            try await self.services.audioCache.removeAll()
            self.resetToSignIn()
        }
    }

    private func loadUserState(userID: String) async throws {
        profile = try await services.progress.loadProfile(userID: userID)
        guard profile != nil else {
            phase = .profileSetup
            return
        }
        progress = try await services.progress.loadProgress(userID: userID)
        await refreshSocial()
        phase = .ready
    }

    private func resetToSignIn() {
        session = nil
        profile = nil
        progress = [:]
        friends = []
        challenges = []
        phase = .signIn
    }

    private func perform(_ work: @escaping @MainActor () async throws -> Void) async {
        isBusy = true
        defer { isBusy = false }
        do {
            try await work()
        } catch {
            presentedError = error.localizedDescription
        }
    }
}
