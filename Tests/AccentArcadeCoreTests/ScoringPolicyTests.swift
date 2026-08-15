import XCTest
@testable import AccentArcadeCore

final class ScoringPolicyTests: XCTestCase {
    func testWeightedScore() {
        let components = ScoreComponents(
            pronunciation: 90,
            fluency: 80,
            prosody: 70,
            completeness: 100,
            criticalFeature: 78
        )
        XCTAssertEqual(ScoringPolicy.normalizedOverall(from: components), 85)
    }

    func testScoreClampsProviderValues() {
        let components = ScoreComponents(
            pronunciation: 110,
            fluency: -20,
            prosody: 80,
            completeness: 100,
            criticalFeature: 75
        )
        XCTAssertEqual(ScoringPolicy.normalizedOverall(from: components), 76)
    }

    func testPracticeAndBossHaveDifferentGates() {
        let components = ScoreComponents(
            pronunciation: 82,
            fluency: 80,
            prosody: 80,
            completeness: 100,
            criticalFeature: 74
        )
        let result = AssessmentResult(
            phraseID: "phrase",
            overall: ScoringPolicy.normalizedOverall(from: components),
            components: components,
            feedback: [],
            coachingMessage: ""
        )

        XCTAssertTrue(ScoringPolicy.passesPractice(result))
        XCTAssertFalse(ScoringPolicy.mastersBoss(result))
    }

    func testStarsAndMasteryXP() {
        XCTAssertEqual(ScoringPolicy.stars(for: 79.9), 0)
        XCTAssertEqual(ScoringPolicy.stars(for: 80), 1)
        XCTAssertEqual(ScoringPolicy.stars(for: 85), 2)
        XCTAssertEqual(ScoringPolicy.stars(for: 93), 3)
        XCTAssertEqual(ScoringPolicy.masteryXP(for: 79), 0)
        XCTAssertEqual(ScoringPolicy.masteryXP(for: 91), 121)
        XCTAssertEqual(ScoringPolicy.masteryXP(for: 100), 130)
    }

    func testStreakSameDayAndConsecutiveDay() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 8, day: 1, hour: 12)))
        let earlierToday = try XCTUnwrap(calendar.date(byAdding: .hour, value: -2, to: now))
        let yesterday = try XCTUnwrap(calendar.date(byAdding: .day, value: -1, to: now))
        let lastWeek = try XCTUnwrap(calendar.date(byAdding: .day, value: -7, to: now))

        XCTAssertEqual(ProgressionPolicy.updatedStreak(current: 8, lastActivity: earlierToday, now: now, calendar: calendar), 8)
        XCTAssertEqual(ProgressionPolicy.updatedStreak(current: 8, lastActivity: yesterday, now: now, calendar: calendar), 9)
        XCTAssertEqual(ProgressionPolicy.updatedStreak(current: 8, lastActivity: lastWeek, now: now, calendar: calendar), 1)
    }
}

