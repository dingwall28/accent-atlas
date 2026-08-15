import AccentArcadeCore
import Observation
import SwiftUI

@MainActor
@Observable
private final class ChallengeSessionModel {
    let challenge: Challenge
    let phrases: [PhraseTarget]
    private let services: AppServices
    private let coach: CoachVoice
    private let currentUserID: String
    private let player: ReferenceAudioPlayer

    var currentIndex = 0
    var attemptsForCurrentPhrase = 0
    var bestResult: AssessmentResult?
    var isRecording = false
    var isScoring = false
    var isPreparingRetry = false
    var errorMessage: String?
    var audioUnavailable = false

    init(
        challenge: Challenge,
        phrases: [PhraseTarget],
        services: AppServices,
        coach: CoachVoice,
        currentUserID: String
    ) {
        self.challenge = challenge
        self.phrases = phrases
        self.services = services
        self.coach = coach
        self.currentUserID = currentUserID
        player = ReferenceAudioPlayer(cache: services.audioCache)
        restorePhraseState()
    }

    var phrase: PhraseTarget { phrases[currentIndex] }
    var progress: Double { Double(currentIndex + 1) / Double(max(1, phrases.count)) }
    var canRetry: Bool { attemptsForCurrentPhrase < ChallengePolicy.maxAttemptsPerPhrase }
    var isLastPhrase: Bool { currentIndex == phrases.count - 1 }
    var bestScore: Double? {
        bestResult?.overall ?? performance?.bestScoresByPhrase[phrase.id]
    }

    private var performance: ChallengePerformance? {
        challenge.performances.first { $0.userID == currentUserID }
    }

    func playReference() async {
        do {
            let played = try await player.play(phraseID: phrase.id, coach: coach)
            audioUnavailable = !played
        }
        catch { errorMessage = error.localizedDescription }
    }

    func toggleRecording() async {
        if isRecording {
            await stopAndScore()
        } else {
            let permission = await services.recorder.requestPermission()
            guard permission == .granted else {
                errorMessage = ServiceError.permissionDenied.localizedDescription
                return
            }
            do {
                try services.recorder.startRecording()
                isRecording = true
                errorMessage = nil
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    func retry() {
        isPreparingRetry = true
        errorMessage = nil
    }

    func advance() {
        guard !isLastPhrase else { return }
        currentIndex += 1
        bestResult = nil
        isPreparingRetry = false
        errorMessage = nil
        audioUnavailable = false
        restorePhraseState()
    }

    func cancel() {
        services.recorder.cancelRecording()
        player.stop()
    }

    private func stopAndScore() async {
        isRecording = false
        isScoring = true
        defer { isScoring = false }
        var audioURL: URL?
        do {
            audioURL = try await services.recorder.stopRecording()
            guard let audioURL else { throw ServiceError.recordingFailed }
            defer { try? FileManager.default.removeItem(at: audioURL) }
            let result = try await services.scoring.score(
                audioURL: audioURL,
                phrase: phrase,
                challengeID: challenge.id
            )
            attemptsForCurrentPhrase += 1
            isPreparingRetry = false
            if bestResult == nil || result.overall > (bestResult?.overall ?? 0) {
                bestResult = result
            }
        } catch {
            if let audioURL { try? FileManager.default.removeItem(at: audioURL) }
            errorMessage = error.localizedDescription
        }
    }

    private func restorePhraseState() {
        attemptsForCurrentPhrase = performance?.attemptCountsByPhrase[phrase.id] ?? 0
    }
}

struct ChallengePlayView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppModel.self) private var appModel
    @State private var session: ChallengeSessionModel?

    let challenge: Challenge

    var body: some View {
        ZStack {
            ArcadeBackground()
            if let session {
                VStack(spacing: 18) {
                    header(session)
                    Spacer()
                    Text("FRIEND CHALLENGE")
                        .font(.caption.bold())
                        .tracking(1.4)
                        .foregroundStyle(ArcadeTheme.gold)
                    Text(session.phrase.text)
                        .font(.largeTitle.bold())
                        .fontDesign(.serif)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(ArcadeTheme.deepInk)
                        .padding(28)
                        .frame(maxWidth: .infinity)
                        .background(ArcadeTheme.cream, in: RoundedRectangle(cornerRadius: 26))
                        .padding(.horizontal, 20)

                    Button {
                        Task { await session.playReference() }
                    } label: {
                        Label("Hear \(appModel.profile?.coach.displayName ?? "coach")", systemImage: "speaker.wave.2.fill")
                    }
                    .font(.headline)
                    .foregroundStyle(ArcadeTheme.mint)

                    if let score = session.bestScore, !session.isPreparingRetry {
                        ScoreRing(score: score, size: 108)
                        Text("Best of \(session.attemptsForCurrentPhrase) attempt\(session.attemptsForCurrentPhrase == 1 ? "" : "s")")
                            .foregroundStyle(ArcadeTheme.muted)
                    } else {
                        recordButton(session)
                    }
                    if session.audioUnavailable {
                        Text("Commissioned actor audio is pending for this development fixture.")
                            .font(.footnote)
                            .foregroundStyle(ArcadeTheme.gold)
                    }
                    if let error = session.errorMessage {
                        Text(error).font(.footnote).foregroundStyle(ArcadeTheme.coral)
                    }
                    Spacer()
                    footer(session)
                }
                .padding(.bottom, 12)
            } else {
                ProgressView().tint(ArcadeTheme.mint)
            }
        }
        .task { buildSession() }
        .onDisappear { session?.cancel() }
    }

    private func header(_ session: ChallengeSessionModel) -> some View {
        HStack(spacing: 14) {
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .frame(width: 42, height: 42)
                    .background(Color.white.opacity(0.08), in: Circle())
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("MODERN RP").font(.caption2.bold()).foregroundStyle(ArcadeTheme.mint)
                    Spacer()
                    Text("\(session.currentIndex + 1) of \(session.phrases.count)")
                        .font(.caption.monospacedDigit())
                }
                ProgressView(value: session.progress).tint(ArcadeTheme.mint)
            }
        }
        .padding()
        .background(ArcadeTheme.deepInk.opacity(0.92))
    }

    private func recordButton(_ session: ChallengeSessionModel) -> some View {
        Button {
            Task { await session.toggleRecording() }
        } label: {
            ZStack {
                Circle().fill(session.isRecording ? ArcadeTheme.coral : ArcadeTheme.cream)
                    .frame(width: 92, height: 92)
                Image(systemName: session.isRecording ? "stop.fill" : "mic.fill")
                    .font(.system(size: 34, weight: .bold))
                    .foregroundStyle(ArcadeTheme.deepInk)
            }
        }
        .disabled(session.isScoring)
        .accessibilityLabel(session.isRecording ? "Stop and score" : "Start recording")
    }

    @ViewBuilder
    private func footer(_ session: ChallengeSessionModel) -> some View {
        if session.bestScore != nil {
            HStack(spacing: 10) {
                if session.canRetry {
                    Button("Try again") { session.retry() }
                        .buttonStyle(ArcadeSecondaryButtonStyle())
                }
                Button(session.isLastPhrase ? "Finish" : "Keep score") {
                    if session.isLastPhrase {
                        Task {
                            await appModel.refreshSocial()
                            dismiss()
                        }
                    } else {
                        session.advance()
                    }
                }
                .buttonStyle(ArcadePrimaryButtonStyle(tint: ArcadeTheme.mint))
            }
            .padding(.horizontal, 20)
        }
    }

    private func buildSession() {
        guard let course = appModel.course else { return }
        let byID = Dictionary(uniqueKeysWithValues: course.phrases.map { ($0.id, $0) })
        let phrases = challenge.phraseIDs.compactMap { byID[$0] }
        guard phrases.count == ChallengePolicy.phraseCount else {
            appModel.presentedError = "This challenge pack is not available on this device."
            dismiss()
            return
        }
        session = ChallengeSessionModel(
            challenge: challenge,
            phrases: phrases,
            services: appModel.services,
            coach: appModel.profile?.coach ?? .evelyn,
            currentUserID: appModel.session?.userID ?? ""
        )
    }
}
