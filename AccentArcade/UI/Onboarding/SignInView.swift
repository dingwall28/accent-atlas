import AuthenticationServices
import SwiftUI

struct SignInView: View {
    @Environment(AppModel.self) private var appModel
    @State private var appleSignIn = AppleSignInModel()

    var body: some View {
        ScrollView {
            VStack(spacing: 26) {
                Spacer(minLength: 36)
                AccentArcadeLogo()

                ZStack {
                    RoundedRectangle(cornerRadius: 34, style: .continuous)
                        .fill(ArcadeTheme.ink)
                        .stroke(Color.white.opacity(0.12), lineWidth: 1)
                    VStack(spacing: 17) {
                        Image(systemName: "waveform.path")
                            .font(.system(size: 58, weight: .semibold))
                            .foregroundStyle(ArcadeTheme.mint)
                        Text("Make the accent\nyour own.")
                            .font(.largeTitle.bold())
                            .fontDesign(.serif)
                            .multilineTextAlignment(.center)
                            .foregroundStyle(ArcadeTheme.cream)
                        Text("Master Modern RP with real voices, precise feedback, and friendly competition.")
                            .font(.body)
                            .multilineTextAlignment(.center)
                            .foregroundStyle(ArcadeTheme.muted)
                            .padding(.horizontal)
                    }
                    .padding(28)
                }

                #if PERSONAL_TEAM_BUILD
                Text("Personal Team preview")
                    .font(.headline)
                    .foregroundStyle(ArcadeTheme.gold)
                Button("Continue with development fixtures") {
                    Task { await appModel.previewSignIn() }
                }
                .buttonStyle(ArcadePrimaryButtonStyle(tint: ArcadeTheme.mint))
                .accessibilityHint("Runs locally without the paid Apple Sign in capability")
                #else
                SignInWithAppleButton(.signIn) { request in
                    appleSignIn.prepare(request)
                } onCompletion: { result in
                    Task { await appleSignIn.complete(result, appModel: appModel) }
                }
                .signInWithAppleButtonStyle(.white)
                .frame(height: 52)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .accessibilityHint("Signs in and continues to coach selection")

                #if DEBUG
                if !appModel.isLive {
                    Button("Preview with development fixtures") {
                        Task { await appModel.previewSignIn() }
                    }
                    .buttonStyle(ArcadeSecondaryButtonStyle())
                    .accessibilityHint("Available only in development builds")
                }
                #endif
                #endif

                Text("Your practice recordings are processed only for scoring and are deleted after the result.")
                    .font(.footnote)
                    .foregroundStyle(ArcadeTheme.muted)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 18)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 30)
        }
        .scrollIndicators(.hidden)
    }
}
