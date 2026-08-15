import AccentArcadeCore
import AuthenticationServices
import SwiftUI

struct ProfileView: View {
    @Environment(AppModel.self) private var appModel
    @State private var showDeleteSheet = false
    @State private var showPrivacy = false
    @State private var copiedInviteCode = false

    private var profile: UserProfile? { appModel.profile }

    var body: some View {
        ZStack {
            ArcadeBackground()
            ScrollView {
                VStack(spacing: 20) {
                    if let profile {
                        profileHeader(profile)
                        profileStats(profile)
                        inviteCard(profile)
                        coachingCard(profile)
                    }
                    privacyCard
                    accountCard
                    if !appModel.isLive { fixtureNotice }
                }
                .padding(18)
                .padding(.bottom, 34)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showPrivacy) { PrivacySheet() }
        .sheet(isPresented: $showDeleteSheet) { DeleteAccountSheet() }
    }

    private func profileHeader(_ profile: UserProfile) -> some View {
        VStack(spacing: 14) {
            CoachAvatar(coach: profile.coach, setting: profile.setting, size: 112)
            VStack(spacing: 3) {
                Text("@\(profile.username)")
                    .font(.largeTitle.bold())
                    .fontDesign(.serif)
                Text("Modern RP learner")
                    .foregroundStyle(ArcadeTheme.muted)
            }
        }
        .padding(.top, 12)
    }

    private func profileStats(_ profile: UserProfile) -> some View {
        HStack(spacing: 9) {
            StatPill(icon: "star.fill", value: profile.xp.formatted(), label: "XP", tint: ArcadeTheme.gold)
            StatPill(icon: "flame.fill", value: "\(profile.streak)", label: "streak", tint: ArcadeTheme.coral)
            StatPill(icon: "trophy.fill", value: "\(profile.wins)", label: "wins", tint: ArcadeTheme.mint)
        }
    }

    private func inviteCard(_ profile: UserProfile) -> some View {
        ArcadeCard {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("YOUR INVITE CODE")
                        .font(.caption2.bold())
                        .tracking(1.3)
                        .foregroundStyle(ArcadeTheme.gold)
                    Text(profile.inviteCode)
                        .font(.title2.bold().monospaced())
                }
                Spacer()
                Button {
                    UIPasteboard.general.string = profile.inviteCode
                    copiedInviteCode = true
                } label: {
                    Label(copiedInviteCode ? "Copied" : "Copy", systemImage: copiedInviteCode ? "checkmark" : "doc.on.doc")
                }
                .font(.subheadline.bold())
                .foregroundStyle(ArcadeTheme.mint)
            }
        }
    }

    private func coachingCard(_ profile: UserProfile) -> some View {
        ArcadeCard(padding: 0) {
            ZStack(alignment: .bottomLeading) {
                CoachArtwork(coach: profile.coach, setting: profile.setting, height: 220)
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(profile.coach.displayName) · \(profile.setting.displayName)")
                        .font(.title3.bold())
                    Text(profile.setting.tagline)
                        .font(.subheadline)
                        .foregroundStyle(ArcadeTheme.muted)
                    Label("AI-generated preview voice", systemImage: "waveform.badge.sparkles")
                        .font(.caption.bold())
                        .foregroundStyle(ArcadeTheme.lilac)
                }
                .padding(18)
            }
        }
    }

    private var privacyCard: some View {
        ArcadeCard {
            Button { showPrivacy = true } label: {
                HStack {
                    Image(systemName: "hand.raised.fill")
                        .foregroundStyle(ArcadeTheme.mint)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Voice & privacy")
                            .font(.headline)
                        Text("What is processed, retained, and shared")
                            .font(.caption)
                            .foregroundStyle(ArcadeTheme.muted)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .foregroundStyle(ArcadeTheme.muted)
                }
            }
            .buttonStyle(.plain)
        }
    }

    private var accountCard: some View {
        ArcadeCard {
            VStack(spacing: 12) {
                Button("Sign out") { Task { await appModel.signOut() } }
                    .buttonStyle(ArcadeSecondaryButtonStyle())
                Button("Delete account", role: .destructive) { showDeleteSheet = true }
                    .font(.subheadline.bold())
                    .foregroundStyle(ArcadeTheme.coral)
            }
        }
    }

    private var fixtureNotice: some View {
        Label(
            "Development fixtures are active. Add Supabase configuration and use a paid Apple team for live services.",
            systemImage: "hammer.fill"
        )
        .font(.footnote)
        .foregroundStyle(ArcadeTheme.gold)
        .padding(14)
        .background(ArcadeTheme.gold.opacity(0.10), in: RoundedRectangle(cornerRadius: 14))
    }
}

private struct DeleteAccountSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppModel.self) private var appModel
    @State private var appleSignIn = AppleSignInModel()

    var body: some View {
        NavigationStack {
            ZStack {
                ArcadeBackground()
                VStack(spacing: 22) {
                    Image(systemName: "trash.circle.fill")
                        .font(.system(size: 62))
                        .foregroundStyle(ArcadeTheme.coral)
                    Text("Delete your account?")
                        .font(.largeTitle.bold())
                        .fontDesign(.serif)
                    Text("This permanently removes your profile, progress, friendships, challenges, and cached actor audio. Confirming with Apple protects you from accidental deletion and revokes the Apple token.")
                        .foregroundStyle(ArcadeTheme.muted)
                        .multilineTextAlignment(.center)

                    if appModel.isLive {
                        SignInWithAppleButton(.continue) { request in
                            appleSignIn.prepareDeletion(request)
                        } onCompletion: { result in
                            Task {
                                if await appleSignIn.completeDeletion(result, appModel: appModel) {
                                    dismiss()
                                }
                            }
                        }
                        .signInWithAppleButtonStyle(.white)
                        .frame(height: 52)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                        .accessibilityLabel("Confirm deletion with Apple")
                    } else {
                        Button("Delete fixture account", role: .destructive) {
                            Task {
                                await appModel.deleteAccount()
                                dismiss()
                            }
                        }
                        .buttonStyle(ArcadePrimaryButtonStyle())
                    }
                    Button("Keep my account") { dismiss() }
                        .buttonStyle(ArcadeSecondaryButtonStyle())
                }
                .padding(24)
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .preferredColorScheme(.dark)
    }
}

private struct PrivacySheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("Practice audio") {
                    Text("Each recording is a short phrase used only to return pronunciation feedback. The app deletes its temporary file after scoring, including on errors and cancellation.")
                    Text("Friends see scores, stars, wins, XP, and streaks. They never receive your recording.")
                }
                Section("Account data") {
                    Text("Your Apple-backed account stores a username, coach preference, progress, friendships, and challenge results.")
                    Text("Delete Account removes the profile and associated data through the trusted backend.")
                }
                Section("Voice rights") {
                    Text("This preview uses pre-generated Google Cloud British AI voices. Accent Arcade never synthesizes reference speech on your phone and does not present Evelyn or Theo as real performers.")
                    Text("A future human-voice release will use contracted native actors whose recordings may not be cloned or used for model training without separate written permission.")
                }
            }
            .navigationTitle("Voice & privacy")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
