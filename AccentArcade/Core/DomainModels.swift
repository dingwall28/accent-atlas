import Foundation

public enum Accent: String, Codable, CaseIterable, Identifiable, Sendable {
    case modernRP = "modern-rp"
    case irish
    case scottish
    case australian
    case canadian

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .modernRP: "Modern RP"
        case .irish: "Irish"
        case .scottish: "Scottish"
        case .australian: "Australian"
        case .canadian: "Canadian"
        }
    }

    public var isAvailable: Bool { self == .modernRP }
}

public enum CoachVoice: String, Codable, CaseIterable, Identifiable, Sendable {
    case evelyn
    case theo

    public var id: String { rawValue }

    public var displayName: String { rawValue.capitalized }

    public var shortDescription: String {
        switch self {
        case .evelyn: "Warm, precise, and quick-witted"
        case .theo: "Encouraging, relaxed, and dryly funny"
        }
    }
}

public enum LessonSetting: String, Codable, CaseIterable, Identifiable, Sendable {
    case academy
    case pub

    public var id: String { rawValue }
    public var displayName: String { rawValue.capitalized }

    public var tagline: String {
        switch self {
        case .academy: "Polished phrases and precise coaching"
        case .pub: "Natural banter with the same Modern RP target"
        }
    }
}

public enum ExerciseKind: String, Codable, Sendable {
    case instruction
    case listeningChoice = "listening-choice"
    case practice
    case boss
}

public struct PhraseTarget: Codable, Hashable, Identifiable, Sendable {
    public let id: String
    public let text: String
    public let slowText: String?
    public let criticalFeature: String
    public let coachingTip: String
    public let setting: LessonSetting?

    public init(
        id: String,
        text: String,
        slowText: String? = nil,
        criticalFeature: String,
        coachingTip: String,
        setting: LessonSetting? = nil
    ) {
        self.id = id
        self.text = text
        self.slowText = slowText
        self.criticalFeature = criticalFeature
        self.coachingTip = coachingTip
        self.setting = setting
    }
}

public struct ListeningOption: Codable, Hashable, Identifiable, Sendable {
    public let id: String
    public let label: String
    public let isCorrect: Bool

    public init(id: String, label: String, isCorrect: Bool) {
        self.id = id
        self.label = label
        self.isCorrect = isCorrect
    }
}

public struct Exercise: Codable, Hashable, Identifiable, Sendable {
    public let id: String
    public let kind: ExerciseKind
    public let title: String
    public let instruction: String
    public let phrase: PhraseTarget?
    public let listeningOptions: [ListeningOption]?

    public init(
        id: String,
        kind: ExerciseKind,
        title: String,
        instruction: String,
        phrase: PhraseTarget? = nil,
        listeningOptions: [ListeningOption]? = nil
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.instruction = instruction
        self.phrase = phrase
        self.listeningOptions = listeningOptions
    }
}

public struct Lesson: Codable, Hashable, Identifiable, Sendable {
    public let id: String
    public let unitID: String
    public let order: Int
    public let title: String
    public let subtitle: String
    public let criticalFeature: String
    public let exercises: [Exercise]

    public init(
        id: String,
        unitID: String,
        order: Int,
        title: String,
        subtitle: String,
        criticalFeature: String,
        exercises: [Exercise]
    ) {
        self.id = id
        self.unitID = unitID
        self.order = order
        self.title = title
        self.subtitle = subtitle
        self.criticalFeature = criticalFeature
        self.exercises = exercises
    }

    public var spokenPhrases: [PhraseTarget] {
        exercises.compactMap(\.phrase)
    }

    public var bossPhrase: PhraseTarget? {
        exercises.first(where: { $0.kind == .boss })?.phrase
    }
}

public struct CourseUnit: Codable, Hashable, Identifiable, Sendable {
    public let id: String
    public let order: Int
    public let title: String
    public let subtitle: String
    public let accent: Accent
    public let lessons: [Lesson]

    public init(
        id: String,
        order: Int,
        title: String,
        subtitle: String,
        accent: Accent,
        lessons: [Lesson]
    ) {
        self.id = id
        self.order = order
        self.title = title
        self.subtitle = subtitle
        self.accent = accent
        self.lessons = lessons
    }
}

public struct CourseManifest: Codable, Sendable {
    public let version: String
    public let accent: Accent
    public let units: [CourseUnit]

    public init(version: String, accent: Accent, units: [CourseUnit]) {
        self.version = version
        self.accent = accent
        self.units = units
    }

    public var lessons: [Lesson] { units.flatMap(\.lessons) }
    public var phrases: [PhraseTarget] { lessons.flatMap(\.spokenPhrases) }
}

public struct PhonemeFeedback: Codable, Hashable, Identifiable, Sendable {
    public let id: String
    public let phoneme: String
    public let score: Double
    public let word: String
    public let tip: String
    public let startMilliseconds: Int?
    public let endMilliseconds: Int?

    public init(
        id: String,
        phoneme: String,
        score: Double,
        word: String,
        tip: String,
        startMilliseconds: Int? = nil,
        endMilliseconds: Int? = nil
    ) {
        self.id = id
        self.phoneme = phoneme
        self.score = score
        self.word = word
        self.tip = tip
        self.startMilliseconds = startMilliseconds
        self.endMilliseconds = endMilliseconds
    }
}

public struct ScoreComponents: Codable, Hashable, Sendable {
    public let pronunciation: Double
    public let fluency: Double
    public let prosody: Double
    public let completeness: Double
    public let criticalFeature: Double

    public init(
        pronunciation: Double,
        fluency: Double,
        prosody: Double,
        completeness: Double,
        criticalFeature: Double
    ) {
        self.pronunciation = pronunciation
        self.fluency = fluency
        self.prosody = prosody
        self.completeness = completeness
        self.criticalFeature = criticalFeature
    }
}

public struct AssessmentResult: Codable, Hashable, Identifiable, Sendable {
    public let id: String
    public let phraseID: String
    public let overall: Double
    public let components: ScoreComponents
    public let feedback: [PhonemeFeedback]
    public let coachingMessage: String
    public let assessedAt: Date

    public init(
        id: String = UUID().uuidString,
        phraseID: String,
        overall: Double,
        components: ScoreComponents,
        feedback: [PhonemeFeedback],
        coachingMessage: String,
        assessedAt: Date = Date()
    ) {
        self.id = id
        self.phraseID = phraseID
        self.overall = overall
        self.components = components
        self.feedback = feedback
        self.coachingMessage = coachingMessage
        self.assessedAt = assessedAt
    }
}

public struct ProgressRecord: Codable, Hashable, Identifiable, Sendable {
    public var id: String { lessonID }
    public let lessonID: String
    public var bestScore: Double
    public var stars: Int
    public var attempts: Int
    public var masteredAt: Date?

    public init(
        lessonID: String,
        bestScore: Double = 0,
        stars: Int = 0,
        attempts: Int = 0,
        masteredAt: Date? = nil
    ) {
        self.lessonID = lessonID
        self.bestScore = bestScore
        self.stars = stars
        self.attempts = attempts
        self.masteredAt = masteredAt
    }

    public var isMastered: Bool { masteredAt != nil }
}

public struct UserProfile: Codable, Hashable, Identifiable, Sendable {
    public let id: String
    public var username: String
    public var inviteCode: String
    public var coach: CoachVoice
    public var setting: LessonSetting
    public var xp: Int
    public var streak: Int
    public var lastActivityAt: Date?
    public var wins: Int

    public init(
        id: String,
        username: String,
        inviteCode: String,
        coach: CoachVoice,
        setting: LessonSetting,
        xp: Int = 0,
        streak: Int = 0,
        lastActivityAt: Date? = nil,
        wins: Int = 0
    ) {
        self.id = id
        self.username = username
        self.inviteCode = inviteCode
        self.coach = coach
        self.setting = setting
        self.xp = xp
        self.streak = streak
        self.lastActivityAt = lastActivityAt
        self.wins = wins
    }
}

public enum FriendshipStatus: String, Codable, Sendable {
    case pending
    case accepted
    case blocked
}

public struct Friendship: Codable, Hashable, Identifiable, Sendable {
    public let id: String
    public let memberIDs: [String]
    public let status: FriendshipStatus
    public let requestedBy: String
    public let updatedAt: Date

    public init(
        id: String,
        memberIDs: [String],
        status: FriendshipStatus,
        requestedBy: String,
        updatedAt: Date
    ) {
        self.id = id
        self.memberIDs = memberIDs
        self.status = status
        self.requestedBy = requestedBy
        self.updatedAt = updatedAt
    }
}

public enum ChallengeStatus: String, Codable, Sendable {
    case pending
    case active
    case completed
    case expired
}

public struct ChallengePerformance: Codable, Hashable, Sendable {
    public let userID: String
    public let bestScoresByPhrase: [String: Double]
    public let criticalScoresByPhrase: [String: Double]
    public let attemptCountsByPhrase: [String: Int]
    public let completedAt: Date?

    public init(
        userID: String,
        bestScoresByPhrase: [String: Double] = [:],
        criticalScoresByPhrase: [String: Double] = [:],
        attemptCountsByPhrase: [String: Int] = [:],
        completedAt: Date? = nil
    ) {
        self.userID = userID
        self.bestScoresByPhrase = bestScoresByPhrase
        self.criticalScoresByPhrase = criticalScoresByPhrase
        self.attemptCountsByPhrase = attemptCountsByPhrase
        self.completedAt = completedAt
    }

    public var average: Double {
        guard !bestScoresByPhrase.isEmpty else { return 0 }
        return bestScoresByPhrase.values.reduce(0, +) / Double(bestScoresByPhrase.count)
    }

    public var criticalAverage: Double {
        guard !criticalScoresByPhrase.isEmpty else { return 0 }
        return criticalScoresByPhrase.values.reduce(0, +) / Double(criticalScoresByPhrase.count)
    }
}

public struct Challenge: Codable, Hashable, Identifiable, Sendable {
    public let id: String
    public let accent: Accent
    public let packID: String
    public let phraseIDs: [String]
    public let participantIDs: [String]
    public let performances: [ChallengePerformance]
    public let status: ChallengeStatus
    public let createdAt: Date
    public let expiresAt: Date

    public init(
        id: String,
        accent: Accent,
        packID: String,
        phraseIDs: [String],
        participantIDs: [String],
        performances: [ChallengePerformance],
        status: ChallengeStatus,
        createdAt: Date,
        expiresAt: Date
    ) {
        self.id = id
        self.accent = accent
        self.packID = packID
        self.phraseIDs = phraseIDs
        self.participantIDs = participantIDs
        self.performances = performances
        self.status = status
        self.createdAt = createdAt
        self.expiresAt = expiresAt
    }
}
