import XCTest
@testable import AccentArcadeCore

final class ProgressionAndChallengeTests: XCTestCase {
    func testLessonUnlocksOnlyAfterPreviousMastery() throws {
        let course = try CourseCatalog.loadBundled()
        let firstUnit = try XCTUnwrap(course.units.first)
        let first = firstUnit.lessons[0]
        let second = firstUnit.lessons[1]

        XCTAssertTrue(ProgressionPolicy.isLessonUnlocked(first, in: firstUnit, allUnits: course.units, progress: [:]))
        XCTAssertFalse(ProgressionPolicy.isLessonUnlocked(second, in: firstUnit, allUnits: course.units, progress: [:]))

        let progress = [
            first.id: ProgressRecord(
                lessonID: first.id,
                bestScore: 88,
                stars: 2,
                attempts: 2,
                masteredAt: Date()
            )
        ]
        XCTAssertTrue(ProgressionPolicy.isLessonUnlocked(second, in: firstUnit, allUnits: course.units, progress: progress))
    }

    func testChallengeUsesCriticalFeatureAsTiebreaker() {
        let phrases = (1...5).map { "p\($0)" }
        let challenge = Challenge(
            id: "challenge",
            accent: .modernRP,
            packID: "starter-five",
            phraseIDs: phrases,
            participantIDs: ["a", "b"],
            performances: [
                ChallengePerformance(
                    userID: "a",
                    bestScoresByPhrase: Dictionary(uniqueKeysWithValues: zip(phrases, Array(repeating: 85.0, count: 5))),
                    criticalScoresByPhrase: Dictionary(uniqueKeysWithValues: zip(phrases, Array(repeating: 82.0, count: 5))),
                    completedAt: Date()
                ),
                ChallengePerformance(
                    userID: "b",
                    bestScoresByPhrase: Dictionary(uniqueKeysWithValues: zip(phrases, Array(repeating: 85.0, count: 5))),
                    criticalScoresByPhrase: Dictionary(uniqueKeysWithValues: zip(phrases, Array(repeating: 79.0, count: 5))),
                    completedAt: Date()
                )
            ],
            status: .completed,
            createdAt: Date(),
            expiresAt: Date().addingTimeInterval(3_600)
        )

        XCTAssertEqual(ChallengePolicy.outcome(for: challenge), .winner(userID: "a"))
    }

    func testFourthAttemptDoesNotReplaceBestScore() {
        XCTAssertEqual(ChallengePolicy.bestScore(existing: 82, candidate: 94, attemptNumber: 4), 82)
        XCTAssertEqual(ChallengePolicy.bestScore(existing: 82, candidate: 94, attemptNumber: 3), 94)
    }

    func testExpiredChallengeWithTwoIncompletePlayersHasNoWinner() {
        let phrases = (1...5).map { "p\($0)" }
        let first = ChallengePerformance(
            userID: "a",
            bestScoresByPhrase: ["p1": 90, "p2": 90],
            criticalScoresByPhrase: ["p1": 80, "p2": 80]
        )
        let second = ChallengePerformance(
            userID: "b",
            bestScoresByPhrase: ["p1": 100],
            criticalScoresByPhrase: ["p1": 100]
        )
        let challenge = Challenge(
            id: "expired",
            accent: .modernRP,
            packID: "starter-five",
            phraseIDs: phrases,
            participantIDs: ["a", "b"],
            performances: [first, second],
            status: .expired,
            createdAt: Date().addingTimeInterval(-ChallengePolicy.duration),
            expiresAt: Date().addingTimeInterval(-1)
        )

        XCTAssertEqual(ChallengePolicy.averageScore(for: first, in: challenge), 36)
        XCTAssertEqual(ChallengePolicy.outcome(for: challenge), .noWinner)
    }

    func testCompletedPlayerWinsWhenOpponentDoesNotFinishBeforeExpiry() {
        let phrases = (1...5).map { "p\($0)" }
        let completed = ChallengePerformance(
            userID: "a",
            bestScoresByPhrase: Dictionary(
                uniqueKeysWithValues: zip(phrases, Array(repeating: 72.0, count: 5))
            ),
            criticalScoresByPhrase: Dictionary(
                uniqueKeysWithValues: zip(phrases, Array(repeating: 76.0, count: 5))
            ),
            completedAt: Date()
        )
        let partial = ChallengePerformance(
            userID: "b",
            bestScoresByPhrase: ["p1": 100, "p2": 100, "p3": 100, "p4": 100],
            criticalScoresByPhrase: ["p1": 100, "p2": 100, "p3": 100, "p4": 100]
        )
        let challenge = Challenge(
            id: "forfeit",
            accent: .modernRP,
            packID: "starter-five",
            phraseIDs: phrases,
            participantIDs: ["a", "b"],
            performances: [completed, partial],
            status: .expired,
            createdAt: Date().addingTimeInterval(-ChallengePolicy.duration),
            expiresAt: Date().addingTimeInterval(-1)
        )

        XCTAssertEqual(ChallengePolicy.outcome(for: challenge), .winner(userID: "a"))
    }
}
