import Foundation

public enum ChallengeOutcome: Equatable, Sendable {
    case winner(userID: String)
    case tie
    case noWinner
    case incomplete
}

public enum ChallengePolicy {
    public static let phraseCount = 5
    public static let maxAttemptsPerPhrase = 3
    public static let duration: TimeInterval = 48 * 60 * 60
    public static let completionXP = 50
    public static let winBonusXP = 25

    public static func outcome(for challenge: Challenge, now: Date = Date()) -> ChallengeOutcome {
        guard challenge.performances.count == 2 else { return .incomplete }

        let resultsRevealed = challenge.status == .completed ||
            challenge.status == .expired ||
            challenge.performances.allSatisfy { $0.bestScoresByPhrase.count == phraseCount } ||
            now >= challenge.expiresAt
        guard resultsRevealed else { return .incomplete }

        let completed = challenge.performances.filter { performance in
            challenge.phraseIDs.allSatisfy { phraseID in
                performance.bestScoresByPhrase[phraseID] != nil
            }
        }
        if challenge.status == .expired || now >= challenge.expiresAt {
            if completed.isEmpty { return .noWinner }
            if completed.count == 1 { return .winner(userID: completed[0].userID) }
        }

        let first = challenge.performances[0]
        let second = challenge.performances[1]
        let firstAverage = averageScore(for: first, in: challenge)
        let secondAverage = averageScore(for: second, in: challenge)
        let firstCritical = criticalAverage(for: first, in: challenge)
        let secondCritical = criticalAverage(for: second, in: challenge)

        if abs(firstAverage - secondAverage) >= 0.05 {
            return .winner(userID: firstAverage > secondAverage ? first.userID : second.userID)
        }
        if abs(firstCritical - secondCritical) >= 0.05 {
            return .winner(
                userID: firstCritical > secondCritical ? first.userID : second.userID
            )
        }
        return .tie
    }

    public static func averageScore(
        for performance: ChallengePerformance,
        in challenge: Challenge
    ) -> Double {
        average(performance.bestScoresByPhrase, phraseIDs: challenge.phraseIDs)
    }

    public static func criticalAverage(
        for performance: ChallengePerformance,
        in challenge: Challenge
    ) -> Double {
        average(performance.criticalScoresByPhrase, phraseIDs: challenge.phraseIDs)
    }

    public static func bestScore(existing: Double?, candidate: Double, attemptNumber: Int) -> Double? {
        guard (1...maxAttemptsPerPhrase).contains(attemptNumber) else { return existing }
        return max(existing ?? 0, min(100, max(0, candidate)))
    }

    private static func average(_ values: [String: Double], phraseIDs: [String]) -> Double {
        guard !phraseIDs.isEmpty else { return 0 }
        let total = phraseIDs.reduce(0) { $0 + (values[$1] ?? 0) }
        return total / Double(phraseIDs.count)
    }
}
