import AccentArcadeCore
import SwiftUI

struct LearnView: View {
    @Environment(AppModel.self) private var appModel
    @State private var selectedLesson: Lesson?
    @State private var showAccents = false

    private var profile: UserProfile? { appModel.profile }

    var body: some View {
        ZStack {
            ArcadeBackground()
            ScrollView {
                LazyVStack(spacing: 20) {
                    header
                    stats
                    courseHero
                    accentSelector
                    if let course = appModel.course {
                        ForEach(course.units) { unit in
                            CourseUnitCard(
                                unit: unit,
                                allUnits: course.units,
                                progress: appModel.progress
                            ) { lesson in
                                selectedLesson = lesson
                            }
                        }
                    }
                    accentRoadmap
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 34)
            }
            .scrollIndicators(.hidden)
            .refreshable {
                await appModel.refreshProgress()
                await appModel.refreshSocial()
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .fullScreenCover(item: $selectedLesson) { lesson in
            LessonFlowView(lesson: lesson)
        }
    }

    private var header: some View {
        HStack(alignment: .center) {
            AccentArcadeLogo(compact: true)
            Spacer()
            if let profile {
                CoachAvatar(coach: profile.coach, setting: profile.setting, size: 48)
            }
        }
        .padding(.top, 10)
    }

    private var stats: some View {
        HStack(spacing: 10) {
            StatPill(
                icon: "star.fill",
                value: (profile?.xp ?? 0).formatted(),
                label: "XP",
                tint: ArcadeTheme.gold
            )
            StatPill(
                icon: "flame.fill",
                value: "\(profile?.streak ?? 0)",
                label: "day streak",
                tint: ArcadeTheme.coral
            )
        }
    }

    private var accentSelector: some View {
        Button {
            withAnimation(.snappy) { showAccents.toggle() }
        } label: {
            ArcadeCard(padding: 15) {
                HStack {
                    Image(systemName: "building.columns.fill")
                        .foregroundStyle(ArcadeTheme.mint)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("CURRENT ACCENT")
                            .font(.caption2.bold())
                            .tracking(1.2)
                            .foregroundStyle(ArcadeTheme.muted)
                        Text("Modern RP")
                            .font(.headline)
                            .foregroundStyle(ArcadeTheme.cream)
                    }
                    Spacer()
                    Image(systemName: showAccents ? "chevron.up" : "chevron.down")
                        .foregroundStyle(ArcadeTheme.muted)
                }
            }
        }
        .buttonStyle(.plain)
    }

    private var courseHero: some View {
        let mastered = appModel.progress.values.filter(\.isMastered).count
        return ZStack(alignment: .topLeading) {
            Image("CourseHeader")
                .resizable()
                .scaledToFill()
                .frame(height: 190)
                .clipped()
            LinearGradient(
                colors: [ArcadeTheme.deepInk.opacity(0.88), .clear],
                startPoint: .leading,
                endPoint: .trailing
            )
            VStack(alignment: .leading, spacing: 7) {
                Text("YOUR MODERN RP JOURNEY")
                    .font(.caption2.bold())
                    .tracking(1.3)
                    .foregroundStyle(ArcadeTheme.mint)
                Text("Find your\nBritish rhythm")
                    .font(.title.bold())
                    .fontDesign(.serif)
                Text("\(mastered) of 24 lessons mastered")
                    .font(.caption.bold().monospacedDigit())
                    .foregroundStyle(ArcadeTheme.gold)
            }
            .padding(20)
        }
        .frame(height: 190)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(Color.white.opacity(0.10), lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Modern RP course, \(mastered) of 24 lessons mastered")
    }

    @ViewBuilder
    private var accentRoadmap: some View {
        if showAccents {
            ArcadeCard {
                VStack(alignment: .leading, spacing: 12) {
                    Text("The accent arcade is growing")
                        .font(.headline)
                    ForEach(Accent.allCases.filter { !$0.isAvailable }) { accent in
                        ComingSoonAccentCard(accent: accent)
                    }
                }
            }
            .transition(.move(edge: .top).combined(with: .opacity))
        }
    }
}

private struct CourseUnitCard: View {
    let unit: CourseUnit
    let allUnits: [CourseUnit]
    let progress: [String: ProgressRecord]
    let selectLesson: (Lesson) -> Void

    private var mastered: Int {
        unit.lessons.filter { progress[$0.id]?.isMastered == true }.count
    }

    var body: some View {
        ArcadeCard(padding: 0) {
            VStack(spacing: 0) {
                HStack(spacing: 14) {
                    ZStack {
                        Circle().fill(ArcadeTheme.mint)
                        Text("\(unit.order)")
                            .font(.title2.bold().monospacedDigit())
                            .foregroundStyle(ArcadeTheme.deepInk)
                    }
                    .frame(width: 52, height: 52)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(unit.title)
                            .font(.title3.bold())
                        Text(unit.subtitle)
                            .font(.caption)
                            .foregroundStyle(ArcadeTheme.muted)
                            .lineLimit(2)
                    }
                    Spacer()
                    Text("\(mastered)/4")
                        .font(.subheadline.bold().monospacedDigit())
                        .foregroundStyle(ArcadeTheme.gold)
                }
                .padding(18)

                ProgressView(value: Double(mastered), total: 4)
                    .tint(ArcadeTheme.mint)
                    .padding(.horizontal, 18)
                    .padding(.bottom, 16)

                Divider().overlay(Color.white.opacity(0.12))

                VStack(spacing: 0) {
                    ForEach(unit.lessons) { lesson in
                        let unlocked = ProgressionPolicy.isLessonUnlocked(
                            lesson,
                            in: unit,
                            allUnits: allUnits,
                            progress: progress
                        )
                        LessonRow(
                            lesson: lesson,
                            record: progress[lesson.id],
                            isUnlocked: unlocked
                        ) {
                            selectLesson(lesson)
                        }
                        if lesson.id != unit.lessons.last?.id {
                            Divider().overlay(Color.white.opacity(0.08)).padding(.leading, 66)
                        }
                    }
                }
            }
        }
    }
}

private struct LessonRow: View {
    let lesson: Lesson
    let record: ProgressRecord?
    let isUnlocked: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                ZStack {
                    Circle()
                        .fill(record?.isMastered == true ? ArcadeTheme.mint : Color.white.opacity(0.08))
                    Image(systemName: icon)
                        .foregroundStyle(record?.isMastered == true ? ArcadeTheme.deepInk : ArcadeTheme.muted)
                }
                .frame(width: 38, height: 38)

                VStack(alignment: .leading, spacing: 2) {
                    Text(lesson.title)
                        .font(.headline)
                        .foregroundStyle(isUnlocked ? ArcadeTheme.cream : ArcadeTheme.muted)
                    Text(lesson.criticalFeature.replacingOccurrences(of: "-", with: " ").capitalized)
                        .font(.caption)
                        .foregroundStyle(ArcadeTheme.muted)
                }
                Spacer()
                if let record, record.stars > 0 {
                    HStack(spacing: 2) {
                        ForEach(0..<3, id: \.self) { index in
                            Image(systemName: index < record.stars ? "star.fill" : "star")
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(ArcadeTheme.gold)
                } else {
                    Image(systemName: isUnlocked ? "chevron.right" : "lock.fill")
                        .foregroundStyle(ArcadeTheme.muted)
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
        }
        .buttonStyle(.plain)
        .disabled(!isUnlocked)
        .accessibilityHint(isUnlocked ? "Opens the lesson" : "Master the previous lesson to unlock")
    }

    private var icon: String {
        if record?.isMastered == true { return "checkmark" }
        return isUnlocked ? "waveform" : "lock.fill"
    }
}
