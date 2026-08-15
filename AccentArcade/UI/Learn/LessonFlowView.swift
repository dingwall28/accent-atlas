import AccentArcadeCore
import SwiftUI

struct LessonFlowView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(AppModel.self) private var appModel
    @State private var session: LessonSessionModel?
    @State private var celebrate = false

    let lesson: Lesson

    var body: some View {
        ZStack {
            ArcadeBackground()
            if let session {
                VStack(spacing: 0) {
                    lessonHeader(session: session)
                    ScrollView {
                        Group {
                            switch session.exercise.kind {
                            case .instruction:
                                InstructionExerciseView(session: session)
                            case .listeningChoice:
                                ListeningExerciseView(session: session)
                            case .practice, .boss:
                                SpeakingExerciseView(session: session)
                            }
                        }
                        .padding(20)
                        .padding(.bottom, 120)
                    }
                    .scrollIndicators(.hidden)
                }
                .safeAreaInset(edge: .bottom) {
                    lessonFooter(session: session)
                }

                if celebrate {
                    CelebrationOverlay()
                        .transition(.opacity)
                        .allowsHitTesting(false)
                }
            } else {
                ProgressView().tint(ArcadeTheme.mint)
            }
        }
        .preferredColorScheme(.dark)
        .sensoryFeedback(.success, trigger: celebrate)
        .task {
            session = LessonSessionModel(
                lesson: lesson,
                services: appModel.services,
                coach: appModel.profile?.coach ?? .evelyn
            )
        }
        .onDisappear { session?.cancel() }
    }

    private func lessonHeader(session: LessonSessionModel) -> some View {
        HStack(spacing: 14) {
            Button {
                session.cancel()
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.headline)
                    .frame(width: 42, height: 42)
                    .background(Color.white.opacity(0.08), in: Circle())
            }
            .accessibilityLabel("Close lesson")

            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Text("MODERN RP")
                        .font(.caption2.bold())
                        .tracking(1.1)
                        .foregroundStyle(ArcadeTheme.mint)
                    Spacer()
                    Text("\(session.currentIndex + 1) of \(lesson.exercises.count)")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(ArcadeTheme.muted)
                }
                ProgressView(value: session.progress)
                    .tint(ArcadeTheme.mint)
                    .animation(reduceMotion ? nil : .snappy, value: session.currentIndex)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .background(ArcadeTheme.deepInk.opacity(0.92))
    }

    @ViewBuilder
    private func lessonFooter(session: LessonSessionModel) -> some View {
        VStack(spacing: 10) {
            if let error = session.errorMessage {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(ArcadeTheme.coral)
                    .multilineTextAlignment(.center)
            }

            switch session.exercise.kind {
            case .instruction:
                Button("Begin") { session.advance() }
                    .buttonStyle(ArcadePrimaryButtonStyle(tint: ArcadeTheme.mint))
            case .listeningChoice:
                Button(session.listeningAnswerIsCorrect ? "Continue" : "Choose the target") {
                    session.advance()
                }
                .buttonStyle(ArcadePrimaryButtonStyle(tint: ArcadeTheme.mint))
                .disabled(!session.listeningAnswerIsCorrect)
            case .practice:
                if session.passedCurrentSpeakingExercise {
                    Button("Continue") { session.advance() }
                        .buttonStyle(ArcadePrimaryButtonStyle(tint: ArcadeTheme.mint))
                } else if session.result != nil {
                    Button("Try again") { session.retry() }
                        .buttonStyle(ArcadePrimaryButtonStyle())
                }
            case .boss:
                if session.passedCurrentSpeakingExercise, let result = session.result {
                    Button("Master lesson") {
                        Task {
                            celebrate = true
                            await appModel.recordFixtureMastery(lessonID: lesson.id, result: result)
                            if !reduceMotion { try? await Task.sleep(for: .milliseconds(650)) }
                            dismiss()
                        }
                    }
                    .buttonStyle(ArcadePrimaryButtonStyle(tint: ArcadeTheme.mint))
                } else if session.result != nil {
                    Button("Return to the target") { session.retry() }
                        .buttonStyle(ArcadePrimaryButtonStyle())
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .background(.ultraThinMaterial)
    }
}

private struct InstructionExerciseView: View {
    @Environment(AppModel.self) private var appModel
    @Bindable var session: LessonSessionModel

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            if let profile = appModel.profile {
                ZStack(alignment: .bottomLeading) {
                    CoachArtwork(coach: profile.coach, setting: profile.setting, height: 285)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(profile.coach.displayName)
                            .font(.title2.bold())
                        Text("Your \(profile.setting.displayName) coach")
                            .foregroundStyle(ArcadeTheme.muted)
                    }
                    .padding(20)
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                Text(session.exercise.title)
                    .font(.largeTitle.bold())
                    .fontDesign(.serif)
                Text(session.exercise.instruction)
                    .font(.title3)
                    .foregroundStyle(ArcadeTheme.muted)
                    .lineSpacing(5)
                Button {
                    Task { await session.playInstruction() }
                } label: {
                    Label("Hear the coach", systemImage: "speaker.wave.2.fill")
                }
                .font(.headline)
                .foregroundStyle(ArcadeTheme.mint)

                if session.actorAudioUnavailable {
                    Text("The commissioned actor file for this development fixture has not been delivered yet.")
                        .font(.footnote)
                        .foregroundStyle(ArcadeTheme.gold)
                }
            }
        }
    }
}

private struct ListeningExerciseView: View {
    @Bindable var session: LessonSessionModel

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 7) {
                Text(session.exercise.title)
                    .font(.largeTitle.bold())
                    .fontDesign(.serif)
                Text(session.exercise.instruction)
                    .foregroundStyle(ArcadeTheme.muted)
            }

            WaveformMark()
                .frame(maxWidth: .infinity)
                .frame(height: 72)
                .padding()
                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 22))

            ForEach(session.exercise.listeningOptions ?? []) { option in
                HStack(spacing: 0) {
                    Button {
                        Task { await session.playListeningOption(option) }
                    } label: {
                        Image(systemName: "speaker.wave.2.fill")
                            .foregroundStyle(ArcadeTheme.mint)
                            .frame(width: 54, height: 58)
                    }
                    .accessibilityLabel("Play option")
                    Button {
                        session.chooseListeningOption(option)
                    } label: {
                    HStack(spacing: 14) {
                        Text(option.label)
                            .font(.headline)
                            .multilineTextAlignment(.leading)
                        Spacer()
                        if session.selectedListeningOptionID == option.id {
                            Image(systemName: option.isCorrect ? "checkmark.circle.fill" : "xmark.circle.fill")
                                .foregroundStyle(option.isCorrect ? ArcadeTheme.mint : ArcadeTheme.coral)
                        }
                    }
                    .foregroundStyle(ArcadeTheme.cream)
                    .padding(.vertical, 18)
                    .padding(.trailing, 18)
                    }
                    .buttonStyle(.plain)
                }
                .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 18))
                .overlay(
                    RoundedRectangle(cornerRadius: 18)
                        .stroke(
                            session.selectedListeningOptionID == option.id
                                ? (option.isCorrect ? ArcadeTheme.mint : ArcadeTheme.coral)
                                : Color.white.opacity(0.12),
                            lineWidth: 1.5
                        )
                )
            }

            if session.actorAudioUnavailable {
                Text("Listening-pair actor files are pending; labels remain visible for development review.")
                    .font(.footnote)
                    .foregroundStyle(ArcadeTheme.gold)
            }

            if session.selectedListeningOptionID != nil, !session.listeningAnswerIsCorrect {
                Text("Not quite. Listen for the target feature and choose again.")
                    .font(.subheadline)
                    .foregroundStyle(ArcadeTheme.coral)
            }
        }
    }
}

private struct SpeakingExerciseView: View {
    @Bindable var session: LessonSessionModel

    private var phrase: PhraseTarget? { session.exercise.phrase }

    var body: some View {
        VStack(spacing: 24) {
            VStack(spacing: 6) {
                Text(session.exercise.kind == .boss ? "MASTERY PHRASE" : "YOUR TURN")
                    .font(.caption.bold())
                    .tracking(1.5)
                    .foregroundStyle(session.exercise.kind == .boss ? ArcadeTheme.gold : ArcadeTheme.mint)
                Text(session.exercise.instruction)
                    .font(.subheadline)
                    .foregroundStyle(ArcadeTheme.muted)
                    .multilineTextAlignment(.center)
            }

            VStack(spacing: 22) {
                HStack(spacing: 14) {
                    Button {
                        Task { await session.playReference() }
                    } label: {
                        Label("Listen", systemImage: "speaker.wave.2.fill")
                    }
                    Button {
                        Task { await session.playReference(slowly: true) }
                    } label: {
                        Label("Slow", systemImage: "tortoise.fill")
                    }
                }
                .font(.subheadline.bold())
                .foregroundStyle(ArcadeTheme.deepInk)

                Text(phrase?.text ?? "")
                    .font(.title.bold())
                    .fontDesign(.serif)
                    .foregroundStyle(ArcadeTheme.deepInk)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.72)
            }
            .padding(26)
            .frame(maxWidth: .infinity)
            .background(ArcadeTheme.cream, in: RoundedRectangle(cornerRadius: 26))

            if session.actorAudioUnavailable {
                Label(
                    "Commissioned actor audio is pending for this development fixture.",
                    systemImage: "waveform.badge.exclamationmark"
                )
                .font(.footnote)
                .foregroundStyle(ArcadeTheme.gold)
                .multilineTextAlignment(.center)
            }

            if let result = session.result {
                ResultCard(result: result, passed: session.passedCurrentSpeakingExercise)
            } else {
                recordingControl
            }
        }
    }

    private var recordingControl: some View {
        VStack(spacing: 18) {
            WaveformMark(color: session.isRecording ? ArcadeTheme.gold : ArcadeTheme.mint)
                .frame(height: 54)
                .opacity(session.isRecording ? 1 : 0.62)

            Button {
                Task { await session.toggleRecording() }
            } label: {
                ZStack {
                    Circle()
                        .fill(session.isRecording ? ArcadeTheme.coral : ArcadeTheme.cream)
                        .frame(width: 92, height: 92)
                    Circle()
                        .stroke(ArcadeTheme.mint.opacity(0.65), lineWidth: 6)
                        .frame(width: 108, height: 108)
                    Image(systemName: session.isRecording ? "stop.fill" : "mic.fill")
                        .font(.system(size: 34, weight: .bold))
                        .foregroundStyle(ArcadeTheme.deepInk)
                }
            }
            .disabled(session.isScoring)
            .accessibilityLabel(session.isRecording ? "Stop and score recording" : "Start recording")

            Text(session.isScoring ? "Scoring without storing your audio…" : (session.isRecording ? "Tap to finish" : "Tap when you’re ready"))
                .font(.subheadline)
                .foregroundStyle(ArcadeTheme.muted)

            if session.isScoring { ProgressView().tint(ArcadeTheme.mint) }
        }
    }
}

private struct ResultCard: View {
    let result: AssessmentResult
    let passed: Bool

    var body: some View {
        ArcadeCard {
            VStack(spacing: 18) {
                HStack(spacing: 18) {
                    ScoreRing(score: result.overall)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(passed ? "Brilliant work" : "Nearly there")
                            .font(.title2.bold())
                            .foregroundStyle(passed ? ArcadeTheme.mint : ArcadeTheme.gold)
                        Text(result.coachingMessage)
                            .font(.subheadline)
                            .foregroundStyle(ArcadeTheme.muted)
                    }
                }
                Divider().overlay(Color.white.opacity(0.12))
                HStack {
                    metric("Sounds", result.components.pronunciation)
                    metric("Rhythm", result.components.prosody)
                    metric("Target", result.components.criticalFeature)
                }
                if let focus = result.feedback.first {
                    Divider().overlay(Color.white.opacity(0.12))
                    VStack(alignment: .leading, spacing: 4) {
                        Text("FOCUSED DRILL · \(focus.word.uppercased())")
                            .font(.caption2.bold())
                            .tracking(1.1)
                            .foregroundStyle(ArcadeTheme.gold)
                        Text(focus.tip)
                            .font(.subheadline)
                            .foregroundStyle(ArcadeTheme.muted)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private func metric(_ label: String, _ value: Double) -> some View {
        VStack(spacing: 3) {
            Text("\(Int(value.rounded()))")
                .font(.headline.monospacedDigit())
            Text(label)
                .font(.caption)
                .foregroundStyle(ArcadeTheme.muted)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

private struct CelebrationOverlay: View {
    var body: some View {
        ZStack {
            Color.black.opacity(0.28).ignoresSafeArea()
            Image(systemName: "sparkles")
                .font(.title)
                .foregroundStyle(ArcadeTheme.coral)
                .offset(x: -118, y: -105)
            Image(systemName: "star.fill")
                .font(.headline)
                .foregroundStyle(ArcadeTheme.mint)
                .offset(x: 126, y: -74)
            Image(systemName: "circle.fill")
                .font(.caption)
                .foregroundStyle(ArcadeTheme.lilac)
                .offset(x: 108, y: 96)
            VStack(spacing: 14) {
                Image(systemName: "trophy.fill")
                    .font(.system(size: 68))
                    .foregroundStyle(ArcadeTheme.gold)
                Text("Lesson mastered")
                    .font(.title.bold())
                    .fontDesign(.serif)
            }
            .padding(32)
            .background(ArcadeTheme.ink, in: RoundedRectangle(cornerRadius: 28))
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isModal)
    }
}
