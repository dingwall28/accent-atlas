import Foundation

public enum CourseCatalogError: Error, Equatable {
    case resourceMissing
    case invalidManifest(String)
}

public enum CourseCatalog {
    public static func loadBundled() throws -> CourseManifest {
        #if SWIFT_PACKAGE
        let resourceBundle = Bundle.module
        #else
        let resourceBundle = Bundle.main
        #endif
        guard let url = resourceBundle.url(forResource: "course-v1", withExtension: "json") else {
            throw CourseCatalogError.resourceMissing
        }
        let data = try Data(contentsOf: url)
        let seed = try JSONDecoder().decode(SeedManifest.self, from: data)
        let manifest = seed.expanded()
        try validate(manifest)
        return manifest
    }

    public static func validate(_ manifest: CourseManifest) throws {
        guard manifest.accent == .modernRP else {
            throw CourseCatalogError.invalidManifest("The v1 manifest must target Modern RP.")
        }
        guard manifest.units.count == 6 else {
            throw CourseCatalogError.invalidManifest("Expected six course units.")
        }
        guard manifest.units.allSatisfy({ $0.lessons.count == 4 }) else {
            throw CourseCatalogError.invalidManifest("Each unit must contain four lessons.")
        }

        let lessonIDs = manifest.lessons.map(\.id)
        guard Set(lessonIDs).count == lessonIDs.count else {
            throw CourseCatalogError.invalidManifest("Lesson IDs must be unique.")
        }

        for lesson in manifest.lessons {
            let practices = lesson.exercises.filter { $0.kind == .practice }
            let bosses = lesson.exercises.filter { $0.kind == .boss }
            let listening = lesson.exercises.filter { $0.kind == .listeningChoice }
            let instructions = lesson.exercises.filter { $0.kind == .instruction }
            guard practices.count == 4,
                  bosses.count == 1,
                  listening.count == 2,
                  instructions.count == 1 else {
                throw CourseCatalogError.invalidManifest(
                    "Lesson \(lesson.id) must contain one instruction, two listening exercises, four practices, and one boss."
                )
            }
        }

        let phraseIDs = manifest.phrases.map(\.id)
        guard Set(phraseIDs).count == phraseIDs.count else {
            throw CourseCatalogError.invalidManifest("Phrase IDs must be unique.")
        }
    }
}

private struct SeedManifest: Decodable {
    let version: String
    let accent: Accent
    let units: [SeedUnit]

    func expanded() -> CourseManifest {
        CourseManifest(
            version: version,
            accent: accent,
            units: units.map { $0.expanded(accent: accent) }
        )
    }
}

private struct SeedUnit: Decodable {
    let id: String
    let order: Int
    let title: String
    let subtitle: String
    let lessons: [SeedLesson]

    func expanded(accent: Accent) -> CourseUnit {
        CourseUnit(
            id: id,
            order: order,
            title: title,
            subtitle: subtitle,
            accent: accent,
            lessons: lessons.map { $0.expanded(unitID: id) }
        )
    }
}

private struct SeedLesson: Decodable {
    let id: String
    let order: Int
    let title: String
    let subtitle: String
    let criticalFeature: String
    let tip: String
    let instruction: String
    let listeningPairs: [SeedListeningPair]
    let phrases: [String]
    let setting: LessonSetting?

    func expanded(unitID: String) -> Lesson {
        var exercises: [Exercise] = [
            Exercise(
                id: "\(id)-instruction",
                kind: .instruction,
                title: title,
                instruction: instruction
            )
        ]

        exercises.append(contentsOf: listeningPairs.enumerated().map { index, pair in
            Exercise(
                id: "\(id)-listen-\(index + 1)",
                kind: .listeningChoice,
                title: "Hear the target",
                instruction: "Which version matches Modern RP?",
                listeningOptions: [
                    ListeningOption(
                        id: "\(id)-listen-\(index + 1)-target",
                        label: pair.target,
                        isCorrect: true
                    ),
                    ListeningOption(
                        id: "\(id)-listen-\(index + 1)-contrast",
                        label: pair.contrast,
                        isCorrect: false
                    )
                ]
            )
        })

        exercises.append(contentsOf: phrases.enumerated().map { index, text in
            let isBoss = index == phrases.count - 1
            return Exercise(
                id: "\(id)-\(isBoss ? "boss" : "practice-\(index + 1)")",
                kind: isBoss ? .boss : .practice,
                title: isBoss ? "Mastery phrase" : "Your turn",
                instruction: isBoss
                    ? "Bring the lesson together. Score 80 with 75 on the target feature."
                    : "Listen, then repeat the phrase naturally.",
                phrase: PhraseTarget(
                    id: "\(id)-phrase-\(index + 1)",
                    text: text,
                    criticalFeature: criticalFeature,
                    coachingTip: tip,
                    setting: setting
                )
            )
        })

        return Lesson(
            id: id,
            unitID: unitID,
            order: order,
            title: title,
            subtitle: subtitle,
            criticalFeature: criticalFeature,
            exercises: exercises
        )
    }
}

private struct SeedListeningPair: Decodable {
    let target: String
    let contrast: String
}
