import AccentArcadeCore
import Foundation

@MainActor
public final class LocalLessonRepository: LessonRepository {
    private var cached: CourseManifest?

    public init() {}

    public func course() async throws -> CourseManifest {
        if let cached { return cached }
        let manifest = try CourseCatalog.loadBundled()
        cached = manifest
        return manifest
    }
}

