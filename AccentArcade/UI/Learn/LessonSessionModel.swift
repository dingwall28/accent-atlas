import AccentArcadeCore
import Foundation
import Observation

@MainActor
@Observable
final class LessonSessionModel {
    let lesson: Lesson
    private let services: AppServices
    private let coach: CoachVoice
    private let audioPlayer: ReferenceAudioPlayer

    var currentIndex = 0
    var result: AssessmentResult?
    var selectedListeningOptionID: String?
    var listeningAnswerIsCorrect = false
    var isRecording = false
    var isScoring = false
    var errorMessage: String?
    var actorAudioUnavailable = false

    init(lesson: Lesson, services: AppServices, coach: CoachVoice) {
        self.lesson = lesson
        self.services = services
        self.coach = coach
        audioPlayer = ReferenceAudioPlayer(cache: services.audioCache)
    }

    var exercise: Exercise { lesson.exercises[currentIndex] }
    var progress: Double { Double(currentIndex + 1) / Double(lesson.exercises.count) }
    var isLastExercise: Bool { currentIndex == lesson.exercises.count - 1 }

    var passedCurrentSpeakingExercise: Bool {
        guard let result else { return false }
        return exercise.kind == .boss
            ? ScoringPolicy.mastersBoss(result)
            : ScoringPolicy.passesPractice(result)
    }

    func chooseListeningOption(_ option: ListeningOption) {
        selectedListeningOptionID = option.id
        listeningAnswerIsCorrect = option.isCorrect
    }

    func advance() {
        guard currentIndex < lesson.exercises.count - 1 else { return }
        currentIndex += 1
        resetExerciseState()
    }

    func retry() {
        result = nil
        errorMessage = nil
        actorAudioUnavailable = false
    }

    func playReference(slowly: Bool = false) async {
        guard let phrase = exercise.phrase else {
            actorAudioUnavailable = true
            return
        }
        do {
            let played = try await audioPlayer.play(
                phraseID: phrase.id,
                coach: coach,
                slowly: slowly
            )
            actorAudioUnavailable = !played
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func playInstruction() async {
        await playAsset(id: exercise.id)
    }

    func playListeningOption(_ option: ListeningOption) async {
        await playAsset(id: option.id)
    }

    func toggleRecording() async {
        if isRecording {
            await finishAndScore()
        } else {
            await beginRecording()
        }
    }

    func cancel() {
        services.recorder.cancelRecording()
        audioPlayer.stop()
    }

    private func beginRecording() async {
        errorMessage = nil
        result = nil
        let permission = await services.recorder.requestPermission()
        guard permission == .granted else {
            errorMessage = ServiceError.permissionDenied.localizedDescription
            return
        }
        do {
            try services.recorder.startRecording()
            isRecording = true
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func finishAndScore() async {
        guard let phrase = exercise.phrase else { return }
        isRecording = false
        isScoring = true
        defer { isScoring = false }

        var audioURL: URL?
        do {
            audioURL = try await services.recorder.stopRecording()
            guard let audioURL else { throw ServiceError.recordingFailed }
            defer { try? FileManager.default.removeItem(at: audioURL) }
            let scored = try await services.scoring.score(
                audioURL: audioURL,
                phrase: phrase,
                challengeID: nil
            )
            result = scored
            let passed = exercise.kind == .boss
                ? ScoringPolicy.mastersBoss(scored)
                : ScoringPolicy.passesPractice(scored)
            let cue = feedbackCue(for: scored, phrase: phrase, passed: passed)
            _ = try? await audioPlayer.play(phraseID: cue, coach: coach)
        } catch {
            if let audioURL { try? FileManager.default.removeItem(at: audioURL) }
            errorMessage = error.localizedDescription
        }
    }

    private func resetExerciseState() {
        result = nil
        selectedListeningOptionID = nil
        listeningAnswerIsCorrect = false
        errorMessage = nil
        actorAudioUnavailable = false
    }


    private func playAsset(id: String) async {
        do {
            let played = try await audioPlayer.play(phraseID: id, coach: coach)
            actorAudioUnavailable = !played
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func feedbackCue(
        for result: AssessmentResult,
        phrase: PhraseTarget,
        passed: Bool
    ) -> String {
        if passed { return "feedback-brilliant" }
        if result.components.completeness < ScoringPolicy.practicePassScore {
            return "feedback-complete"
        }
        if result.components.criticalFeature < ScoringPolicy.criticalFeaturePassScore {
            if ["non-rhotic-r", "linking-r"].contains(phrase.criticalFeature) {
                return "feedback-non-rhotic"
            }
            let vowelFeatures = [
                "schwa", "vowel-length", "trap-bath-split", "lot-thought",
                "rp-diphthongs", "kit-fleece"
            ]
            if vowelFeatures.contains(phrase.criticalFeature) { return "feedback-vowel" }
            return "feedback-target"
        }
        if result.components.prosody < ScoringPolicy.practicePassScore {
            return "feedback-stress"
        }
        if result.components.fluency < ScoringPolicy.practicePassScore {
            return "feedback-connect"
        }
        return "feedback-pace"
    }
}
