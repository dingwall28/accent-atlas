import SwiftUI

enum ArcadeTheme {
    static let ink = Color(hex: 0x152238)
    static let deepInk = Color(hex: 0x0C1728)
    static let cream = Color(hex: 0xFFF7E8)
    static let coral = Color(hex: 0xFF6B5E)
    static let mint = Color(hex: 0x45D6A8)
    static let gold = Color(hex: 0xFFC857)
    static let lilac = Color(hex: 0x8B7CF6)
    static let muted = Color(hex: 0xAAB4C5)

    static let background = LinearGradient(
        colors: [deepInk, ink],
        startPoint: .top,
        endPoint: .bottom
    )
}

extension Color {
    init(hex: UInt, alpha: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: alpha
        )
    }
}

struct ArcadeCard<Content: View>: View {
    let padding: CGFloat
    @ViewBuilder let content: Content

    init(padding: CGFloat = 18, @ViewBuilder content: () -> Content) {
        self.padding = padding
        self.content = content()
    }

    var body: some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(ArcadeTheme.ink.opacity(0.92))
                    .stroke(Color.white.opacity(0.12), lineWidth: 1)
            )
    }
}

struct ArcadePrimaryButtonStyle: ButtonStyle {
    let tint: Color

    init(tint: Color = ArcadeTheme.coral) {
        self.tint = tint
    }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(ArcadeTheme.deepInk)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(tint.opacity(configuration.isPressed ? 0.72 : 1))
            )
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

struct ArcadeSecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(ArcadeTheme.cream)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(Color.white.opacity(configuration.isPressed ? 0.25 : 0.5), lineWidth: 1)
            )
    }
}

struct ArcadeBackground: View {
    var body: some View {
        ZStack {
            ArcadeTheme.background
            Circle()
                .fill(ArcadeTheme.lilac.opacity(0.10))
                .frame(width: 360)
                .blur(radius: 8)
                .offset(x: 180, y: -300)
            Circle()
                .fill(ArcadeTheme.coral.opacity(0.08))
                .frame(width: 320)
                .blur(radius: 8)
                .offset(x: -190, y: 360)
        }
        .ignoresSafeArea()
    }
}
