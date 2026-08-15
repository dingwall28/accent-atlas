import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var appModel

    var body: some View {
        ZStack {
            ArcadeBackground()
            switch appModel.phase {
            case .loading:
                LoadingView()
            case .signIn:
                SignInView()
            case .profileSetup:
                ProfileSetupView()
            case .ready:
                MainTabView()
            }
        }
        .tint(ArcadeTheme.mint)
        .alert(
            "Accent Arcade",
            isPresented: Binding(
                get: { appModel.presentedError != nil },
                set: { if !$0 { appModel.presentedError = nil } }
            ),
            actions: {
                Button("OK", role: .cancel) { appModel.presentedError = nil }
            },
            message: {
                Text(appModel.presentedError ?? "Something went wrong.")
            }
        )
    }
}

private struct LoadingView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var animate = false

    var body: some View {
        VStack(spacing: 30) {
            AccentArcadeLogo()
            WaveformMark()
                .scaleEffect(animate ? 1.08 : 0.92)
                .opacity(animate ? 1 : 0.62)
                .animation(
                    reduceMotion ? nil : .easeInOut(duration: 0.8).repeatForever(autoreverses: true),
                    value: animate
                )
            Text("Warming up your coach…")
                .font(.subheadline)
                .foregroundStyle(ArcadeTheme.muted)
        }
        .onAppear { animate = true }
    }
}

