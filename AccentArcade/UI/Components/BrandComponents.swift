import AccentArcadeCore
import SwiftUI

struct AccentArcadeLogo: View {
    var compact = false
    @ScaledMetric(relativeTo: .title) private var regularSize = 34
    @ScaledMetric(relativeTo: .title2) private var compactSize = 24

    var body: some View {
        HStack(spacing: 12) {
            WaveformMark()
                .frame(width: compact ? 42 : 54, height: compact ? 34 : 44)
            VStack(alignment: .leading, spacing: -3) {
                Text("Accent")
                    .foregroundStyle(ArcadeTheme.cream)
                Text("Arcade")
                    .foregroundStyle(ArcadeTheme.coral)
            }
            .font(.system(size: compact ? compactSize : regularSize, weight: .bold, design: .serif))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Accent Arcade")
    }
}

struct WaveformMark: View {
    private let heights: [CGFloat] = [8, 14, 25, 38, 20, 12, 28, 42, 24, 14, 8]

    var color: Color = ArcadeTheme.mint

    var body: some View {
        HStack(alignment: .center, spacing: 2.5) {
            ForEach(Array(heights.enumerated()), id: \.offset) { index, height in
                Capsule(style: .continuous)
                    .fill(index < heights.count / 2 ? ArcadeTheme.coral : color)
                    .frame(width: 3.2, height: height)
            }
        }
        .accessibilityHidden(true)
    }
}

struct StatPill: View {
    let icon: String
    let value: String
    let label: String
    let tint: Color

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.title3.weight(.bold))
                .foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 1) {
                Text(value)
                    .font(.headline.monospacedDigit())
                Text(label)
                    .font(.caption)
                    .foregroundStyle(ArcadeTheme.muted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(13)
        .background(ArcadeTheme.deepInk.opacity(0.65), in: RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .combine)
    }
}

struct ScoreRing: View {
    let score: Double
    var size: CGFloat = 92

    private var tint: Color {
        switch score {
        case 80...: ArcadeTheme.mint
        case 70..<80: ArcadeTheme.gold
        default: ArcadeTheme.coral
        }
    }

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.12), lineWidth: 9)
            Circle()
                .trim(from: 0, to: max(0.02, min(score / 100, 1)))
                .stroke(tint, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text("\(Int(score.rounded()))")
                .font(.title2.bold().monospacedDigit())
                .foregroundStyle(ArcadeTheme.cream)
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Score \(Int(score.rounded())) out of 100")
    }
}

struct CoachArtwork: View {
    let coach: CoachVoice
    let setting: LessonSetting
    var height: CGFloat = 230

    private var assetName: String {
        switch (coach, setting) {
        case (.evelyn, .academy): "EvelynAcademy"
        case (.evelyn, .pub): "EvelynPub"
        case (.theo, .academy): "TheoAcademy"
        case (.theo, .pub): "TheoPub"
        }
    }

    var body: some View {
        Image(assetName)
            .resizable()
            .scaledToFill()
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(alignment: .bottomLeading) {
                LinearGradient(
                    colors: [.clear, ArcadeTheme.deepInk.opacity(0.92)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: height * 0.46)
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            }
            .accessibilityLabel("\(coach.displayName), \(setting.displayName) coach")
    }
}

struct CoachAvatar: View {
    let coach: CoachVoice
    let setting: LessonSetting
    var size: CGFloat = 54

    var body: some View {
        CoachArtwork(coach: coach, setting: setting, height: size)
            .frame(width: size, height: size)
            .clipShape(Circle())
            .overlay(Circle().stroke(ArcadeTheme.gold, lineWidth: 2))
    }
}

struct ComingSoonAccentCard: View {
    let accent: Accent

    var body: some View {
        HStack {
            Image(systemName: "waveform")
                .foregroundStyle(ArcadeTheme.lilac)
            Text(accent.displayName)
                .font(.headline)
            Spacer()
            Text("COMING SOON")
                .font(.caption2.bold())
                .tracking(1)
                .foregroundStyle(ArcadeTheme.gold)
        }
        .padding(15)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .combine)
    }
}
