import AccentArcadeCore
import XCTest

final class AppSmokeTests: XCTestCase {
    func testCourseResourceLoadsThroughCorePackage() throws {
        let course = try CourseCatalog.loadBundled()
        XCTAssertEqual(course.units.count, 6)
        XCTAssertEqual(course.lessons.count, 24)
    }
}

