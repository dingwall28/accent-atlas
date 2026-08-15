import AccentArcadeCore
import Foundation
import Supabase

@MainActor
public enum SupabaseServiceFactory {
    static func makeLive(configuration: SupabaseConfiguration) -> AppServices {
        AppServices(
            auth: SupabaseAuthService(configuration: configuration),
            lessons: LocalLessonRepository(),
            recorder: AVAudioEngineRecorder(),
            scoring: SupabaseScoringService(configuration: configuration),
            progress: SupabaseProgressService(client: configuration.client),
            friends: SupabaseFriendsService(client: configuration.client),
            challenges: SupabaseChallengeService(client: configuration.client),
            audioCache: SupabaseActorAudioCache(client: configuration.client),
            isLive: true
        )
    }
}

@MainActor
public final class SupabaseAuthService: AuthService {
    private let configuration: SupabaseConfiguration

    public var currentSession: AuthSession? {
        configuration.client.auth.currentSession.map(Self.domainSession)
    }

    init(configuration: SupabaseConfiguration) {
        self.configuration = configuration
    }

    public func restoreSession() async -> AuthSession? {
        guard let session = try? await configuration.client.auth.session else { return nil }
        return Self.domainSession(session)
    }

    public func signInWithApple(
        identityToken: String,
        rawNonce: String,
        fullName: PersonNameComponents?
    ) async throws -> AuthSession {
        let session = try await configuration.client.auth.signInWithIdToken(
            credentials: OpenIDConnectCredentials(
                provider: .apple,
                idToken: identityToken,
                nonce: rawNonce
            )
        )
        return Self.domainSession(session)
    }

    public func signOut() async throws {
        try await configuration.client.auth.signOut()
    }

    public func deleteAccount(appleCredential: AppleDeletionCredential?) async throws {
        guard let appleCredential else {
            throw ServiceError.message("Confirm deletion with Sign in with Apple.")
        }
        let _: EmptyResponse = try await configuration.client.functions.invoke(
            "account-delete",
            options: FunctionInvokeOptions(
                body: AccountDeletionRequest(authorizationCode: appleCredential.authorizationCode)
            )
        )
        try? await configuration.client.auth.signOut(scope: .local)
    }

    private static func domainSession(_ session: Session) -> AuthSession {
        AuthSession(userID: session.user.id.uuidString, email: session.user.email)
    }
}

@MainActor
public final class SupabaseProgressService: ProgressService {
    private let client: SupabaseClient

    init(client: SupabaseClient) {
        self.client = client
    }

    public func loadProfile(userID: String) async throws -> UserProfile? {
        let rows: [ProfileRow] = try await client
            .from("profiles")
            .select()
            .eq("id", value: userID)
            .limit(1)
            .execute()
            .value
        return rows.first?.domain
    }

    public func createProfile(userID: String, draft: ProfileDraft) async throws -> UserProfile {
        do {
            let row: ProfileRow = try await client.functions.invoke(
                "social",
                options: FunctionInvokeOptions(
                    body: SocialRequest(
                        action: "create_profile",
                        username: draft.username,
                        coach: draft.coach.rawValue,
                        setting: draft.setting.rawValue
                    )
                )
            )
            return row.domain
        } catch {
            throw SupabaseErrorMapper.map(error)
        }
    }

    public func loadProgress(userID: String) async throws -> [String: ProgressRecord] {
        let rows: [ProgressRow] = try await client
            .from("lesson_progress")
            .select()
            .eq("user_id", value: userID)
            .execute()
            .value
        return Dictionary(uniqueKeysWithValues: rows.map { ($0.lessonID, $0.domain) })
    }

    public func saveFixtureMastery(
        userID: String,
        lessonID: String,
        result: AssessmentResult
    ) async throws {
        // Live progress is written atomically by the trusted score-attempt Edge Function.
    }
}

@MainActor
public final class SupabaseFriendsService: FriendsService {
    private let client: SupabaseClient

    init(client: SupabaseClient) {
        self.client = client
    }

    public func friends(userID: String) async throws -> [FriendSummary] {
        let response: FriendsResponse = try await invoke(SocialRequest(action: "list_friends"))
        return response.friends.map(\.domain)
    }

    public func sendRequest(userID: String, usernameOrInviteCode: String) async throws {
        let _: EmptyResponse = try await invoke(
            SocialRequest(action: "send_friend_request", query: usernameOrInviteCode)
        )
    }

    public func respond(userID: String, requestID: String, accept: Bool) async throws {
        let _: EmptyResponse = try await invoke(
            SocialRequest(action: "respond_friend_request", requestID: requestID, accept: accept)
        )
    }

    public func remove(userID: String, friendID: String) async throws {
        let _: EmptyResponse = try await invoke(
            SocialRequest(action: "remove_friend", friendID: friendID)
        )
    }

    public func block(userID: String, targetID: String) async throws {
        let _: EmptyResponse = try await invoke(
            SocialRequest(action: "block_user", targetID: targetID)
        )
    }

    public func report(userID: String, targetID: String, reason: String) async throws {
        let _: EmptyResponse = try await invoke(
            SocialRequest(action: "report_user", targetID: targetID, reason: reason)
        )
    }

    private func invoke<Response: Decodable>(_ request: SocialRequest) async throws -> Response {
        do {
            return try await client.functions.invoke(
                "social",
                options: FunctionInvokeOptions(body: request)
            )
        } catch {
            throw SupabaseErrorMapper.map(error)
        }
    }
}

@MainActor
public final class SupabaseChallengeService: ChallengeService {
    private let client: SupabaseClient

    init(client: SupabaseClient) {
        self.client = client
    }

    public func challenges(userID: String) async throws -> [Challenge] {
        let response: ChallengesResponse = try await invoke(SocialRequest(action: "list_challenges"))
        return response.challenges.map(\.domain)
    }

    public func create(userID: String, friendID: String, packID: String) async throws -> Challenge {
        let response: ChallengeRow = try await invoke(
            SocialRequest(action: "create_challenge", friendID: friendID, packID: packID)
        )
        return response.domain
    }

    private func invoke<Response: Decodable>(_ request: SocialRequest) async throws -> Response {
        do {
            return try await client.functions.invoke(
                "social",
                options: FunctionInvokeOptions(body: request)
            )
        } catch {
            throw SupabaseErrorMapper.map(error)
        }
    }
}

@MainActor
public final class SupabaseActorAudioCache: AudioCache {
    private let client: SupabaseClient
    private let fileManager = FileManager.default

    init(client: SupabaseClient) {
        self.client = client
    }

    public func localURL(
        for phraseID: String,
        coach: CoachVoice,
        variant: AudioPlaybackVariant,
        releaseID: String
    ) async throws -> URL? {
        guard let catalog = VoiceReleaseCatalog.loadVerified(releaseID: releaseID),
              let asset = catalog.approvedAsset(
                  phraseID: phraseID,
                  coach: coach,
                  variant: variant
              ) else {
            return VoiceReleaseCatalog.previewBundledURL(
                phraseID: phraseID,
                coach: coach,
                variant: variant,
                releaseID: releaseID
            )
        }
        if let bundled = catalog.verifiedBundledURL(for: asset) { return bundled }

        let directory = try cacheDirectory(releaseID: releaseID)
        let localURL = directory.appendingPathComponent(asset.bundledFileName)
        if fileManager.fileExists(atPath: localURL.path) {
            if try verifiedFile(at: localURL, sha256: asset.sha256) { return localURL }
            try? fileManager.removeItem(at: localURL)
        }

        do {
            let data = try await client.storage
                .from("actor-audio")
                .download(path: asset.remotePath)
            guard data.accentArcadeSHA256 == asset.sha256 else {
                throw ServiceError.invalidResponse
            }
            try data.write(to: localURL, options: .atomic)
            return localURL
        } catch {
            let detail = error.localizedDescription.lowercased()
            if detail.contains("404") || detail.contains("not found") { return nil }
            throw SupabaseErrorMapper.map(error)
        }
    }

    public func removeAll() async throws {
        let directory = try cacheRootDirectory()
        if fileManager.fileExists(atPath: directory.path) {
            try fileManager.removeItem(at: directory)
        }
    }

    private func cacheRootDirectory() throws -> URL {
        let base = try fileManager.url(
            for: .cachesDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let directory = base.appendingPathComponent("ActorAudio", isDirectory: true)
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    private func cacheDirectory(releaseID: String) throws -> URL {
        let directory = try cacheRootDirectory()
            .appendingPathComponent(releaseID, isDirectory: true)
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    private func verifiedFile(at url: URL, sha256: String) throws -> Bool {
        try Data(contentsOf: url, options: .mappedIfSafe).accentArcadeSHA256 == sha256
    }
}

@MainActor
public final class SupabaseScoringService: ScoringService {
    private let configuration: SupabaseConfiguration
    private let session: URLSession

    init(configuration: SupabaseConfiguration, session: URLSession = .shared) {
        self.configuration = configuration
        self.session = session
    }

    public func score(
        audioURL: URL,
        phrase: PhraseTarget,
        challengeID: String?
    ) async throws -> AssessmentResult {
        let authSession: Session
        do {
            authSession = try await configuration.client.auth.session
        } catch {
            throw ServiceError.signedOut
        }

        let endpoint = configuration.url
            .appendingPathComponent("functions/v1/score-attempt")
        let boundary = "AccentArcade-\(UUID().uuidString)"
        let body = try multipartBody(
            boundary: boundary,
            audioURL: audioURL,
            phraseID: phrase.id,
            challengeID: challengeID
        )

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("Bearer \(authSession.accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue(configuration.publishableKey, forHTTPHeaderField: "apikey")
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 30

        do {
            let (data, response) = try await session.upload(for: request, from: body)
            guard let http = response as? HTTPURLResponse else { throw ServiceError.invalidResponse }
            guard (200..<300).contains(http.statusCode) else {
                if http.statusCode == 401 { throw ServiceError.signedOut }
                if http.statusCode == 429 || http.statusCode >= 500 {
                    throw ServiceError.networkUnavailable
                }
                throw SupabaseErrorMapper.serverMessage(from: data) ?? ServiceError.invalidResponse
            }

            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return try decoder.decode(AssessmentResult.self, from: data)
        } catch let error as ServiceError {
            throw error
        } catch is URLError {
            throw ServiceError.networkUnavailable
        } catch {
            throw ServiceError.invalidResponse
        }
    }

    private func multipartBody(
        boundary: String,
        audioURL: URL,
        phraseID: String,
        challengeID: String?
    ) throws -> Data {
        var data = Data()
        func append(_ string: String) { data.append(Data(string.utf8)) }

        let fields = ["phraseID": phraseID, "challengeID": challengeID]
        for (name, value) in fields {
            guard let value else { continue }
            append("--\(boundary)\r\n")
            append("Content-Disposition: form-data; name=\"\(name)\"\r\n\r\n")
            append("\(value)\r\n")
        }

        append("--\(boundary)\r\n")
        append("Content-Disposition: form-data; name=\"audio\"; filename=\"attempt.wav\"\r\n")
        append("Content-Type: audio/wav\r\n\r\n")
        data.append(try Data(contentsOf: audioURL, options: .mappedIfSafe))
        append("\r\n--\(boundary)--\r\n")
        return data
    }
}

private struct EmptyResponse: Decodable {
    let ok: Bool
}

private struct AccountDeletionRequest: Encodable {
    let authorizationCode: String
}

private struct SocialRequest: Encodable {
    let action: String
    var username: String?
    var coach: String?
    var setting: String?
    var query: String?
    var requestID: String?
    var accept: Bool?
    var friendID: String?
    var targetID: String?
    var reason: String?
    var packID: String?
}

private struct FriendsResponse: Decodable {
    let friends: [FriendRow]
}

private struct ChallengesResponse: Decodable {
    let challenges: [ChallengeRow]
}

private struct ProfileRow: Decodable {
    let id: String
    let username: String
    let inviteCode: String
    let coach: CoachVoice
    let setting: LessonSetting
    let xp: Int
    let streak: Int
    let lastActivityAt: Date?
    let wins: Int

    enum CodingKeys: String, CodingKey {
        case id, username, coach, setting, xp, streak, wins
        case inviteCode = "invite_code"
        case lastActivityAt = "last_activity_at"
    }

    var domain: UserProfile {
        UserProfile(
            id: id,
            username: username,
            inviteCode: inviteCode,
            coach: coach,
            setting: setting,
            xp: xp,
            streak: streak,
            lastActivityAt: lastActivityAt,
            wins: wins
        )
    }
}

private struct ProgressRow: Decodable {
    let lessonID: String
    let bestScore: Double
    let stars: Int
    let attempts: Int
    let masteredAt: Date?

    enum CodingKeys: String, CodingKey {
        case stars, attempts
        case lessonID = "lesson_id"
        case bestScore = "best_score"
        case masteredAt = "mastered_at"
    }

    var domain: ProgressRecord {
        ProgressRecord(
            lessonID: lessonID,
            bestScore: bestScore,
            stars: stars,
            attempts: attempts,
            masteredAt: masteredAt
        )
    }
}

private struct FriendRow: Decodable {
    let id: String
    let username: String
    let xp: Int
    let streak: Int
    let wins: Int
    let isPending: Bool

    enum CodingKeys: String, CodingKey {
        case id, username, xp, streak, wins
        case isPending = "is_pending"
    }

    var domain: FriendSummary {
        FriendSummary(
            id: id,
            username: username,
            xp: xp,
            streak: streak,
            wins: wins,
            isPending: isPending
        )
    }
}

private struct ChallengeRow: Decodable {
    let id: String
    let accent: Accent
    let packID: String
    let phraseIDs: [String]
    let participantIDs: [String]
    let performances: [ChallengePerformanceRow]
    let status: ChallengeStatus
    let createdAt: Date
    let expiresAt: Date

    enum CodingKeys: String, CodingKey {
        case id, accent, performances, status
        case packID = "pack_id"
        case phraseIDs = "phrase_ids"
        case participantIDs = "participant_ids"
        case createdAt = "created_at"
        case expiresAt = "expires_at"
    }

    var domain: Challenge {
        Challenge(
            id: id,
            accent: accent,
            packID: packID,
            phraseIDs: phraseIDs,
            participantIDs: participantIDs,
            performances: performances.map(\.domain),
            status: status,
            createdAt: createdAt,
            expiresAt: expiresAt
        )
    }
}

private struct ChallengePerformanceRow: Decodable {
    let userID: String
    let bestScoresByPhrase: [String: Double]
    let criticalScoresByPhrase: [String: Double]
    let attemptCountsByPhrase: [String: Int]
    let completedAt: Date?

    enum CodingKeys: String, CodingKey {
        case userID = "user_id"
        case bestScoresByPhrase = "best_scores_by_phrase"
        case criticalScoresByPhrase = "critical_scores_by_phrase"
        case attemptCountsByPhrase = "attempt_counts_by_phrase"
        case completedAt = "completed_at"
    }

    var domain: ChallengePerformance {
        ChallengePerformance(
            userID: userID,
            bestScoresByPhrase: bestScoresByPhrase,
            criticalScoresByPhrase: criticalScoresByPhrase,
            attemptCountsByPhrase: attemptCountsByPhrase,
            completedAt: completedAt
        )
    }
}

private struct ServerErrorResponse: Decodable {
    let error: String
}

private enum SupabaseErrorMapper {
    static func map(_ error: Error) -> Error {
        if let error = error as? FunctionsError,
           case .httpError(let code, let data) = error {
            if code == 401 { return ServiceError.signedOut }
            if code == 409 { return ServiceError.usernameUnavailable }
            return serverMessage(from: data) ?? ServiceError.invalidResponse
        }
        if error is URLError { return ServiceError.networkUnavailable }
        return error
    }

    static func serverMessage(from data: Data) -> ServiceError? {
        guard let response = try? JSONDecoder().decode(ServerErrorResponse.self, from: data) else {
            return nil
        }
        return .message(response.error)
    }
}
