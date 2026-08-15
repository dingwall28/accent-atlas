import AccentArcadeCore
import Foundation

public struct AuthSession: Sendable, Equatable {
    public let userID: String
    public let email: String?

    public init(userID: String, email: String? = nil) {
        self.userID = userID
        self.email = email
    }
}

public struct FriendSummary: Identifiable, Sendable, Equatable {
    public let id: String
    public let username: String
    public let xp: Int
    public let streak: Int
    public let wins: Int
    public let isPending: Bool

    public init(
        id: String,
        username: String,
        xp: Int,
        streak: Int,
        wins: Int,
        isPending: Bool = false
    ) {
        self.id = id
        self.username = username
        self.xp = xp
        self.streak = streak
        self.wins = wins
        self.isPending = isPending
    }
}

public struct ProfileDraft: Sendable {
    public let username: String
    public let coach: CoachVoice
    public let setting: LessonSetting

    public init(username: String, coach: CoachVoice, setting: LessonSetting) {
        self.username = username
        self.coach = coach
        self.setting = setting
    }
}

public struct AppleDeletionCredential: Sendable {
    public let identityToken: String
    public let rawNonce: String
    public let authorizationCode: String
    public let fullName: PersonNameComponents?

    public init(
        identityToken: String,
        rawNonce: String,
        authorizationCode: String,
        fullName: PersonNameComponents?
    ) {
        self.identityToken = identityToken
        self.rawNonce = rawNonce
        self.authorizationCode = authorizationCode
        self.fullName = fullName
    }
}

public enum RecordingPermission: Sendable {
    case undetermined
    case denied
    case granted
}

public enum ServiceError: LocalizedError, Equatable {
    case notConfigured(String)
    case signedOut
    case invalidResponse
    case usernameUnavailable
    case permissionDenied
    case recordingFailed
    case networkUnavailable
    case message(String)

    public var errorDescription: String? {
        switch self {
        case .notConfigured(let detail): detail
        case .signedOut: "Please sign in again."
        case .invalidResponse: "The service returned an invalid response. Please try again."
        case .usernameUnavailable: "That username is already in use."
        case .permissionDenied: "Microphone access is required for speaking exercises."
        case .recordingFailed: "We couldn’t capture that recording. Please try again."
        case .networkUnavailable: "Scoring needs a connection. Your attempt was not counted."
        case .message(let detail): detail
        }
    }
}

@MainActor
public protocol AuthService: AnyObject {
    var currentSession: AuthSession? { get }
    func restoreSession() async -> AuthSession?
    func signInWithApple(identityToken: String, rawNonce: String, fullName: PersonNameComponents?) async throws -> AuthSession
    func signOut() async throws
    func deleteAccount(appleCredential: AppleDeletionCredential?) async throws
}

@MainActor
public protocol LessonRepository: AnyObject {
    func course() async throws -> CourseManifest
}

@MainActor
public protocol AudioRecordingService: AnyObject {
    var permission: RecordingPermission { get }
    var isRecording: Bool { get }
    func requestPermission() async -> RecordingPermission
    func startRecording() throws
    func stopRecording() async throws -> URL
    func cancelRecording()
}

@MainActor
public protocol ScoringService: AnyObject {
    func score(audioURL: URL, phrase: PhraseTarget, challengeID: String?) async throws -> AssessmentResult
}

@MainActor
public protocol ProgressService: AnyObject {
    func loadProfile(userID: String) async throws -> UserProfile?
    func createProfile(userID: String, draft: ProfileDraft) async throws -> UserProfile
    func loadProgress(userID: String) async throws -> [String: ProgressRecord]
    func saveFixtureMastery(userID: String, lessonID: String, result: AssessmentResult) async throws
}

@MainActor
public protocol FriendsService: AnyObject {
    func friends(userID: String) async throws -> [FriendSummary]
    func sendRequest(userID: String, usernameOrInviteCode: String) async throws
    func respond(userID: String, requestID: String, accept: Bool) async throws
    func remove(userID: String, friendID: String) async throws
    func block(userID: String, targetID: String) async throws
    func report(userID: String, targetID: String, reason: String) async throws
}

@MainActor
public protocol ChallengeService: AnyObject {
    func challenges(userID: String) async throws -> [Challenge]
    func create(userID: String, friendID: String, packID: String) async throws -> Challenge
}

@MainActor
public protocol AudioCache: AnyObject {
    func localURL(
        for phraseID: String,
        coach: CoachVoice,
        variant: AudioPlaybackVariant,
        releaseID: String
    ) async throws -> URL?
    func removeAll() async throws
}

@MainActor
public final class AppServices {
    public let auth: any AuthService
    public let lessons: any LessonRepository
    public let recorder: any AudioRecordingService
    public let scoring: any ScoringService
    public let progress: any ProgressService
    public let friends: any FriendsService
    public let challenges: any ChallengeService
    public let audioCache: any AudioCache
    public let isLive: Bool

    public init(
        auth: any AuthService,
        lessons: any LessonRepository,
        recorder: any AudioRecordingService,
        scoring: any ScoringService,
        progress: any ProgressService,
        friends: any FriendsService,
        challenges: any ChallengeService,
        audioCache: any AudioCache,
        isLive: Bool
    ) {
        self.auth = auth
        self.lessons = lessons
        self.recorder = recorder
        self.scoring = scoring
        self.progress = progress
        self.friends = friends
        self.challenges = challenges
        self.audioCache = audioCache
        self.isLive = isLive
    }
}
