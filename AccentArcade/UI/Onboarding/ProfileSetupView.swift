import AccentArcadeCore
import SwiftUI

struct ProfileSetupView: View {
    @Environment(AppModel.self) private var appModel
    @State private var username = ""
    @State private var coach: CoachVoice = .evelyn
    @State private var setting: LessonSetting = .academy
    @State private var previewPlayer: ReferenceAudioPlayer?
    @State private var previewUnavailable = false
    @FocusState private var usernameFocused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                AccentArcadeLogo(compact: true)
                    .frame(maxWidth: .infinity, alignment: .leading)

                VStack(alignment: .leading, spacing: 8) {
                    Text("Build your coaching room")
                        .font(.largeTitle.bold())
                        .fontDesign(.serif)
                        .foregroundStyle(ArcadeTheme.cream)
                    Text("Choose the voice and atmosphere independently. Both teach the same Modern RP target.")
                        .foregroundStyle(ArcadeTheme.muted)
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("YOUR USERNAME")
                        .font(.caption.bold())
                        .tracking(1.4)
                        .foregroundStyle(ArcadeTheme.gold)
                    TextField("e.g. brilliant_badger", text: $username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($usernameFocused)
                        .padding(15)
                        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 15))
                        .overlay(
                            RoundedRectangle(cornerRadius: 15)
                                .stroke(Color.white.opacity(0.18), lineWidth: 1)
                        )
                        .accessibilityHint("Use three to twenty lowercase letters, numbers, or underscores")
                }

                VStack(alignment: .leading, spacing: 12) {
                    Text("CHOOSE YOUR COACH")
                        .font(.caption.bold())
                        .tracking(1.4)
                        .foregroundStyle(ArcadeTheme.gold)
                    ForEach(CoachVoice.allCases) { option in
                        CoachChoiceCard(
                            coach: option,
                            setting: setting,
                            isSelected: coach == option
                        ) {
                            withAnimation(.snappy) { coach = option }
                        }
                    }
                    Button {
                        Task { await playCoachPreview() }
                    } label: {
                        Label(
                            "Hear \(coach.displayName) in the \(setting.displayName)",
                            systemImage: "speaker.wave.2.fill"
                        )
                    }
                    .font(.subheadline.bold())
                    .foregroundStyle(ArcadeTheme.mint)
                    if previewUnavailable {
                        Text("Native-actor previews are pending in this development build.")
                            .font(.footnote)
                            .foregroundStyle(ArcadeTheme.gold)
                    }
                }

                VStack(alignment: .leading, spacing: 12) {
                    Text("CHOOSE THE SETTING")
                        .font(.caption.bold())
                        .tracking(1.4)
                        .foregroundStyle(ArcadeTheme.gold)
                    Picker("Lesson setting", selection: $setting) {
                        ForEach(LessonSetting.allCases) { option in
                            Text(option.displayName).tag(option)
                        }
                    }
                    .pickerStyle(.segmented)

                    Text(setting.tagline)
                        .font(.subheadline)
                        .foregroundStyle(ArcadeTheme.muted)
                }

                Button {
                    usernameFocused = false
                    Task {
                        await appModel.createProfile(
                            username: username,
                            coach: coach,
                            setting: setting
                        )
                    }
                } label: {
                    if appModel.isBusy {
                        ProgressView().tint(ArcadeTheme.deepInk)
                    } else {
                        Label("Start the course", systemImage: "arrow.right")
                    }
                }
                .buttonStyle(ArcadePrimaryButtonStyle(tint: ArcadeTheme.mint))
                .disabled(appModel.isBusy)
            }
            .padding(24)
        }
        .scrollDismissesKeyboard(.interactively)
        .scrollIndicators(.hidden)
        .onDisappear { previewPlayer?.stop() }
    }

    private func playCoachPreview() async {
        let player = previewPlayer ?? ReferenceAudioPlayer(cache: appModel.services.audioCache)
        previewPlayer = player
        do {
            let played = try await player.play(
                phraseID: "onboarding-\(setting.rawValue)",
                coach: coach
            )
            previewUnavailable = !played
        } catch {
            previewUnavailable = true
            appModel.presentedError = error.localizedDescription
        }
    }
}

private struct CoachChoiceCard: View {
    let coach: CoachVoice
    let setting: LessonSetting
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack(alignment: .bottomLeading) {
                CoachArtwork(coach: coach, setting: setting, height: 190)
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text(coach.displayName)
                            .font(.title2.bold())
                        if isSelected {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(ArcadeTheme.mint)
                        }
                    }
                    Text(coach.shortDescription)
                        .font(.subheadline)
                        .foregroundStyle(ArcadeTheme.muted)
                    Label("AI-generated preview voice", systemImage: "waveform.badge.sparkles")
                        .font(.caption2.bold())
                        .foregroundStyle(ArcadeTheme.lilac)
                }
                .padding(17)
            }
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(isSelected ? ArcadeTheme.mint : Color.clear, lineWidth: 3)
            )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
