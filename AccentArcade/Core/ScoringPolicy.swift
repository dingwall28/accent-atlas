import Foundation

public enum ScoringPolicy {
    public static let practicePassScore = 70.0
    public static let bossPassScore = 80.0
    public static let criticalFeaturePassScore = 75.0

    public static func normalizedOverall(from components: ScoreComponents) -> Double {
        let score =
            clamp(components.pronunciation) * 0.50 +
            clamp(components.fluency) * 0.20 +
            clamp(components.prosody) * 0.20 +
            clamp(components.completeness) * 0.10
        return rounded(score)
    }

    public static func passesPractice(_ result: AssessmentResult) -> Bool {
        result.overall >= practicePassScore
    }

    public static func mastersBoss(_ result: AssessmentResult) -> Bool {
        result.overall >= bossPassScore &&
            result.components.criticalFeature >= criticalFeaturePassScore
    }

    public static func stars(for score: Double) -> Int {
        switch score {
        case 93...: 3
        case 85..<93: 2
        case 80..<85: 1
        default: 0
        }
    }

    public static func masteryXP(for score: Double) -> Int {
        guard score >= bossPassScore else { return 0 }
        let bonus = min(30, max(0, Int(score.rounded(.down)) - 70))
        return 100 + bonus
    }

    public static func coachingMessage(
        for components: ScoreComponents,
        targetTip: String
    ) -> String {
        if components.completeness < practicePassScore {
            return "Keep every word in the phrase. Then try it once more at a relaxed pace."
        }
        if components.criticalFeature < criticalFeaturePassScore {
            return targetTip
        }
        if components.prosody < practicePassScore {
            return "Let the stressed words carry the sentence and keep the small words light."
        }
        if components.fluency < practicePassScore {
            return "Join the words into one thought instead of giving each word equal space."
        }
        return "Brilliant work — clear sounds, natural rhythm, and a confident finish."
    }

    private static func clamp(_ score: Double) -> Double {
        min(100, max(0, score))
    }

    private static func rounded(_ score: Double) -> Double {
        (score * 10).rounded() / 10
    }
}

public enum ProgressionPolicy {
    public static func isLessonUnlocked(
        _ lesson: Lesson,
        in unit: CourseUnit,
        allUnits: [CourseUnit],
        progress: [String: ProgressRecord]
    ) -> Bool {
        guard let unitIndex = allUnits.firstIndex(where: { $0.id == unit.id }),
              let lessonIndex = unit.lessons.firstIndex(where: { $0.id == lesson.id }) else {
            return false
        }

        if unitIndex == 0 && lessonIndex == 0 { return true }

        if lessonIndex > 0 {
            let previousLesson = unit.lessons[lessonIndex - 1]
            return progress[previousLesson.id]?.isMastered == true
        }

        let previousUnit = allUnits[unitIndex - 1]
        return previousUnit.lessons.allSatisfy { progress[$0.id]?.isMastered == true }
    }

    public static func updatedStreak(
        current: Int,
        lastActivity: Date?,
        now: Date,
        calendar: Calendar = .current
    ) -> Int {
        guard let lastActivity else { return 1 }
        if calendar.isDate(lastActivity, inSameDayAs: now) { return max(1, current) }
        guard let yesterday = calendar.date(byAdding: .day, value: -1, to: now),
              calendar.isDate(lastActivity, inSameDayAs: yesterday) else {
            return 1
        }
        return max(1, current + 1)
    }
}

