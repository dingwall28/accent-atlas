import XCTest
@testable import AccentArcadeCore

final class CourseCatalogTests: XCTestCase {
    func testBundledCourseHasRequiredShape() throws {
        let course = try CourseCatalog.loadBundled()

        XCTAssertEqual(course.version, "1.0.0")
        XCTAssertEqual(course.accent, .modernRP)
        XCTAssertEqual(course.units.count, 6)
        XCTAssertEqual(course.lessons.count, 24)
        XCTAssertEqual(course.phrases.count, 120)
        XCTAssertEqual(course.units.first?.title, "Listening & Placement")
        XCTAssertEqual(course.units.last?.title, "Pub Conversations")
        XCTAssertEqual(course.lessons.last?.bossPhrase?.text, "I ordered one round and somehow became captain of the darts team.")
    }

    func testEveryLessonExpandsToExpectedExerciseLoop() throws {
        let course = try CourseCatalog.loadBundled()

        for lesson in course.lessons {
            XCTAssertEqual(lesson.exercises.count, 8, lesson.id)
            XCTAssertEqual(lesson.exercises.filter { $0.kind == .instruction }.count, 1)
            XCTAssertEqual(lesson.exercises.filter { $0.kind == .listeningChoice }.count, 2)
            XCTAssertEqual(lesson.exercises.filter { $0.kind == .practice }.count, 4)
            XCTAssertEqual(lesson.exercises.filter { $0.kind == .boss }.count, 1)
        }
    }
}

