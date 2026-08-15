import AccentArcadeCore
import Foundation

@MainActor
public final class FixtureAuthService: AuthService {
    public private(set) var currentSession: AuthSession?

    public init(signedIn: Bool = false) {
        currentSession = signedIn ? AuthSession(userID: "preview-user", email: "preview@accentarcade.local") : nil
    }

    public func restoreSession() async -> AuthSession? { currentSession }

    public func signInWithApple(
        identityToken: String,
        rawNonce: String,
        fullName: PersonNameComponents?
    ) async throws -> AuthSession {
        let session = AuthSession(userID: "preview-user", email: "preview@accentarcade.local")
        currentSession = session
        return session
    }

    public func previewSignIn() -> AuthSession {
        let session = AuthSession(userID: "preview-user", email: "preview@accentarcade.local")
        currentSession = session
        return session
    }

    public func signOut() async throws { currentSession = nil }
    public func deleteAccount(appleCredential: AppleDeletionCredential?) async throws { currentSession = nil }
}

@MainActor
public final class FixtureProgressService: ProgressService {
    private var profile: UserProfile?
    private var records: [String: ProgressRecord]

    public init(seedProfile: UserProfile? = nil, records: [String: ProgressRecord] = [:]) {
        profile = seedProfile
        self.records = records
    }

    public func loadProfile(userID: String) async throws -> UserProfile? { profile }

    public func createProfile(userID: String, draft: ProfileDraft) async throws -> UserProfile {
        let newProfile = UserProfile(
            id: userID,
            username: draft.username,
            inviteCode: "RP6FUN",
            coach: draft.coach,
            setting: draft.setting,
            xp: 2_450,
            streak: 14,
            lastActivityAt: Date(),
            wins: 4
        )
        profile = newProfile
        return newProfile
    }

    public func loadProgress(userID: String) async throws -> [String: ProgressRecord] { records }

    public func saveFixtureMastery(
        userID: String,
        lessonID: String,
        result: AssessmentResult
    ) async throws {
        var record = records[lessonID] ?? ProgressRecord(lessonID: lessonID)
        let wasMastered = record.isMastered
        record.attempts += 1
        record.bestScore = max(record.bestScore, result.overall)
        if ScoringPolicy.mastersBoss(result) {
            record.stars = max(record.stars, ScoringPolicy.stars(for: result.overall))
            record.masteredAt = record.masteredAt ?? Date()
            if !wasMastered, var profile {
                profile.xp += ScoringPolicy.masteryXP(for: result.overall)
                profile.streak = ProgressionPolicy.updatedStreak(
                    current: profile.streak,
                    lastActivity: profile.lastActivityAt,
                    now: Date()
                )
                profile.lastActivityAt = Date()
                self.profile = profile
            }
        }
        records[lessonID] = record
    }
}

@MainActor
public final class FixtureScoringService: ScoringService {
    private var attemptsByPhrase: [String: Int] = [:]
    private let challengeStore: FixtureChallengeStore?

    public init() { challengeStore = nil }

    init(challengeStore: FixtureChallengeStore) {
        self.challengeStore = challengeStore
    }

    public func score(
        audioURL: URL,
        phrase: PhraseTarget,
        challengeID: String?
    ) async throws -> AssessmentResult {
        try await Task.sleep(for: .milliseconds(650))
        let attempt = (attemptsByPhrase[phrase.id] ?? 0) + 1
        attemptsByPhrase[phrase.id] = attempt

        let base = attempt == 1 ? 68.0 : min(96, 82 + Double(attempt * 3))
        let components = ScoreComponents(
            pronunciation: base,
            fluency: min(100, base + 4),
            prosody: min(100, base + 1),
            completeness: attempt == 1 ? 78 : 100,
            criticalFeature: attempt == 1 ? 66 : min(100, base + 2)
        )
        let overall = ScoringPolicy.normalizedOverall(from: components)
        let result = AssessmentResult(
            phraseID: phrase.id,
            overall: overall,
            components: components,
            feedback: [
                PhonemeFeedback(
                    id: "\(phrase.id)-target",
                    phoneme: phrase.criticalFeature,
                    score: components.criticalFeature,
                    word: phrase.text.split(separator: " ").last.map(String.init) ?? phrase.text,
                    tip: phrase.coachingTip
                )
            ],
            coachingMessage: ScoringPolicy.coachingMessage(
                for: components,
                targetTip: phrase.coachingTip
            )
        )
        if let challengeID {
            challengeStore?.record(
                challengeID: challengeID,
                userID: "preview-user",
                phraseID: phrase.id,
                result: result
            )
        }
        return result
    }
}

@MainActor
public final class FixtureFriendsService: FriendsService {
    private var fixtureFriends: [FriendSummary] = [
        FriendSummary(id: "jamie", username: "jamie_says", xp: 2_210, streak: 9, wins: 3),
        FriendSummary(id: "maya", username: "maya_makes", xp: 1_980, streak: 6, wins: 2),
        FriendSummary(id: "request-sam", username: "sam_speaks", xp: 840, streak: 2, wins: 0, isPending: true)
    ]

    public init() {}

    public func friends(userID: String) async throws -> [FriendSummary] { fixtureFriends }

    public func sendRequest(userID: String, usernameOrInviteCode: String) async throws {
        let clean = usernameOrInviteCode.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { throw ServiceError.message("Enter a username or invite code.") }
        guard !fixtureFriends.contains(where: { $0.username.caseInsensitiveCompare(clean) == .orderedSame }) else {
            return
        }
        fixtureFriends.append(
            FriendSummary(id: UUID().uuidString, username: clean, xp: 0, streak: 0, wins: 0, isPending: true)
        )
    }

    public func respond(userID: String, requestID: String, accept: Bool) async throws {
        guard let index = fixtureFriends.firstIndex(where: { $0.id == requestID }) else { return }
        if accept {
            let old = fixtureFriends[index]
            fixtureFriends[index] = FriendSummary(
                id: old.id,
                username: old.username,
                xp: old.xp,
                streak: old.streak,
                wins: old.wins
            )
        } else {
            fixtureFriends.remove(at: index)
        }
    }

    public func remove(userID: String, friendID: String) async throws {
        fixtureFriends.removeAll { $0.id == friendID }
    }

    public func block(userID: String, targetID: String) async throws {
        fixtureFriends.removeAll { $0.id == targetID }
    }

    public func report(userID: String, targetID: String, reason: String) async throws {}
}

@MainActor
public final class FixtureChallengeService: ChallengeService {
    private let store: FixtureChallengeStore

    public init() {
        store = FixtureChallengeStore()
    }

    init(store: FixtureChallengeStore) {
        self.store = store
    }

    public func challenges(userID: String) async throws -> [Challenge] { store.stored }

    public func create(userID: String, friendID: String, packID: String) async throws -> Challenge {
        store.create(userID: userID, friendID: friendID, packID: packID)
    }
}

@MainActor
final class FixtureChallengeStore {
    var stored: [Challenge] = []
    private let phraseIDs = (1...5).map { "u6-l4-final-phrase-\($0)" }

    init() {
        let created = Date().addingTimeInterval(-3_600)
        stored = [
            Challenge(
                id: "fixture-challenge",
                accent: .modernRP,
                packID: "final-five",
                phraseIDs: phraseIDs,
                participantIDs: ["preview-user", "jamie"],
                performances: [
                    ChallengePerformance(
                        userID: "preview-user",
                        bestScoresByPhrase: Dictionary(uniqueKeysWithValues: zip(phraseIDs, [95.0, 88.0, 72.0, 91.0, 90.0])),
                        criticalScoresByPhrase: Dictionary(uniqueKeysWithValues: zip(phraseIDs, [92.0, 84.0, 76.0, 89.0, 88.0])),
                        completedAt: Date()
                    ),
                    ChallengePerformance(
                        userID: "jamie",
                        bestScoresByPhrase: Dictionary(uniqueKeysWithValues: zip(phraseIDs, [82.0, 76.0, 78.0, 83.0, 74.0])),
                        criticalScoresByPhrase: Dictionary(uniqueKeysWithValues: zip(phraseIDs, [80.0, 74.0, 78.0, 81.0, 72.0])),
                        completedAt: Date()
                    )
                ],
                status: .completed,
                createdAt: created,
                expiresAt: created.addingTimeInterval(ChallengePolicy.duration)
            )
        ]
    }

    func create(userID: String, friendID: String, packID: String) -> Challenge {
        let now = Date()
        let challenge = Challenge(
            id: UUID().uuidString,
            accent: .modernRP,
            packID: packID,
            phraseIDs: phraseIDs,
            participantIDs: [userID, friendID],
            performances: [
                ChallengePerformance(userID: userID),
                ChallengePerformance(userID: friendID)
            ],
            status: .active,
            createdAt: now,
            expiresAt: now.addingTimeInterval(ChallengePolicy.duration)
        )
        stored.insert(challenge, at: 0)
        return challenge
    }

    func record(
        challengeID: String,
        userID: String,
        phraseID: String,
        result: AssessmentResult
    ) {
        guard let challengeIndex = stored.firstIndex(where: { $0.id == challengeID }) else { return }
        let challenge = stored[challengeIndex]
        guard let performanceIndex = challenge.performances.firstIndex(where: { $0.userID == userID }) else {
            return
        }
        var performances = challenge.performances
        let old = performances[performanceIndex]
        let attempts = (old.attemptCountsByPhrase[phraseID] ?? 0) + 1
        guard attempts <= ChallengePolicy.maxAttemptsPerPhrase else { return }
        var best = old.bestScoresByPhrase
        var critical = old.criticalScoresByPhrase
        var counts = old.attemptCountsByPhrase
        best[phraseID] = max(best[phraseID] ?? 0, result.overall)
        critical[phraseID] = max(
            critical[phraseID] ?? 0,
            result.components.criticalFeature
        )
        counts[phraseID] = attempts
        performances[performanceIndex] = ChallengePerformance(
            userID: userID,
            bestScoresByPhrase: best,
            criticalScoresByPhrase: critical,
            attemptCountsByPhrase: counts,
            completedAt: best.count == ChallengePolicy.phraseCount ? Date() : nil
        )
        let completed = performances.allSatisfy {
            $0.bestScoresByPhrase.count == ChallengePolicy.phraseCount
        }
        stored[challengeIndex] = Challenge(
            id: challenge.id,
            accent: challenge.accent,
            packID: challenge.packID,
            phraseIDs: challenge.phraseIDs,
            participantIDs: challenge.participantIDs,
            performances: performances,
            status: completed ? .completed : .active,
            createdAt: challenge.createdAt,
            expiresAt: challenge.expiresAt
        )
    }
}

@MainActor
public final class FixtureAudioCache: AudioCache {
    public init() {}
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
        return catalog.verifiedBundledURL(for: asset)
    }
    public func removeAll() async throws {}
}

@MainActor
public extension AppServices {
    static func fixtures(signedIn: Bool = false) -> AppServices {
        let challengeStore = FixtureChallengeStore()
        return AppServices(
            auth: FixtureAuthService(signedIn: signedIn),
            lessons: LocalLessonRepository(),
            recorder: AVAudioEngineRecorder(),
            scoring: FixtureScoringService(challengeStore: challengeStore),
            progress: FixtureProgressService(),
            friends: FixtureFriendsService(),
            challenges: FixtureChallengeService(store: challengeStore),
            audioCache: FixtureAudioCache(),
            isLive: false
        )
    }
}
