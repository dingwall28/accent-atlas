import AccentArcadeCore
import SwiftUI

struct FriendsView: View {
    @Environment(AppModel.self) private var appModel
    @State private var showAddFriend = false
    @State private var selectedChallenge: Challenge?
    @State private var managedFriend: FriendSummary?

    var body: some View {
        ZStack {
            ArcadeBackground()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 20) {
                    header
                    if !pendingRequests.isEmpty { pendingSection }
                    friendsSection
                    challengesSection
                }
                .padding(18)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
            .refreshable { await appModel.refreshSocial() }
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showAddFriend) { AddFriendSheet() }
        .fullScreenCover(item: $selectedChallenge) { challenge in
            ChallengePlayView(challenge: challenge)
        }
        .confirmationDialog(
            managedFriend.map { "Manage @\($0.username)" } ?? "Manage friend",
            isPresented: Binding(
                get: { managedFriend != nil },
                set: { if !$0 { managedFriend = nil } }
            ),
            presenting: managedFriend
        ) { friend in
            Button("Report username") {
                Task { await appModel.reportUsername(friendID: friend.id) }
            }
            Button("Remove friend", role: .destructive) {
                Task { await appModel.removeFriend(friendID: friend.id) }
            }
            Button("Block user", role: .destructive) {
                Task { await appModel.blockFriend(friendID: friend.id) }
            }
        } message: { _ in
            Text("Blocking removes the friendship and prevents new friend requests.")
        }
    }

    private var pendingRequests: [FriendSummary] { appModel.friends.filter(\.isPending) }
    private var acceptedFriends: [FriendSummary] { appModel.friends.filter { !$0.isPending } }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 5) {
                Text("Friends")
                    .font(.largeTitle.bold())
                    .fontDesign(.serif)
                Text("Private matches. No chat, no shared recordings.")
                    .font(.subheadline)
                    .foregroundStyle(ArcadeTheme.muted)
            }
            Spacer()
            Button { showAddFriend = true } label: {
                Image(systemName: "person.badge.plus")
                    .font(.title3.bold())
                    .frame(width: 46, height: 46)
                    .background(ArcadeTheme.mint, in: Circle())
                    .foregroundStyle(ArcadeTheme.deepInk)
            }
            .accessibilityLabel("Add a friend")
        }
        .padding(.top, 10)
    }

    private var pendingSection: some View {
        VStack(alignment: .leading, spacing: 11) {
            sectionTitle("FRIEND REQUESTS")
            ForEach(pendingRequests) { friend in
                ArcadeCard(padding: 14) {
                    HStack {
                        FriendInitial(username: friend.username)
                        VStack(alignment: .leading) {
                            Text("@\(friend.username)").font(.headline)
                            Text("wants to practise with you")
                                .font(.caption)
                                .foregroundStyle(ArcadeTheme.muted)
                        }
                        Spacer()
                        Button {
                            Task { await appModel.respondToFriendRequest(id: friend.id, accept: false) }
                        } label: {
                            Image(systemName: "xmark")
                        }
                        .accessibilityLabel("Decline \(friend.username)")
                        Button {
                            Task { await appModel.respondToFriendRequest(id: friend.id, accept: true) }
                        } label: {
                            Image(systemName: "checkmark")
                                .foregroundStyle(ArcadeTheme.deepInk)
                                .frame(width: 36, height: 36)
                                .background(ArcadeTheme.mint, in: Circle())
                        }
                        .accessibilityLabel("Accept \(friend.username)")
                    }
                }
            }
        }
    }

    private var friendsSection: some View {
        VStack(alignment: .leading, spacing: 11) {
            sectionTitle("YOUR FRIENDS")
            if acceptedFriends.isEmpty {
                ArcadeCard {
                    ContentUnavailableView(
                        "No friends yet",
                        systemImage: "person.2",
                        description: Text("Add someone by username or invite code to begin a private challenge.")
                    )
                }
            } else {
                ForEach(acceptedFriends) { friend in
                    FriendCard(
                        friend: friend,
                        challenge: { Task { await appModel.createChallenge(friendID: friend.id) } },
                        manage: { managedFriend = friend }
                    )
                }
            }
        }
    }

    private var challengesSection: some View {
        VStack(alignment: .leading, spacing: 11) {
            sectionTitle("CHALLENGES")
            if appModel.challenges.isEmpty {
                Text("Challenge a friend to the same five phrases. Best of three attempts per phrase wins.")
                    .font(.subheadline)
                    .foregroundStyle(ArcadeTheme.muted)
                    .padding(.vertical, 8)
            } else {
                ForEach(appModel.challenges) { challenge in
                    ChallengeCard(
                        challenge: challenge,
                        currentUserID: appModel.session?.userID ?? ""
                    ) {
                        selectedChallenge = challenge
                    }
                }
            }
        }
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.caption.bold())
            .tracking(1.4)
            .foregroundStyle(ArcadeTheme.gold)
    }
}

private struct FriendCard: View {
    let friend: FriendSummary
    let challenge: () -> Void
    let manage: () -> Void

    var body: some View {
        ArcadeCard(padding: 15) {
            HStack(spacing: 13) {
                FriendInitial(username: friend.username)
                VStack(alignment: .leading, spacing: 4) {
                    Text("@\(friend.username)")
                        .font(.headline)
                    HStack(spacing: 10) {
                        Label("\(friend.xp) XP", systemImage: "star.fill")
                        Label("\(friend.streak)", systemImage: "flame.fill")
                        Label("\(friend.wins) wins", systemImage: "trophy.fill")
                    }
                    .font(.caption)
                    .foregroundStyle(ArcadeTheme.muted)
                }
                Spacer()
                Button("Play", action: challenge)
                    .font(.subheadline.bold())
                    .foregroundStyle(ArcadeTheme.deepInk)
                    .padding(.horizontal, 15)
                    .padding(.vertical, 9)
                    .background(ArcadeTheme.mint, in: Capsule())
                    .accessibilityLabel("Challenge \(friend.username)")
                Button(action: manage) {
                    Image(systemName: "ellipsis")
                        .frame(width: 36, height: 36)
                }
                .accessibilityLabel("Manage \(friend.username)")
            }
        }
    }
}

private struct FriendInitial: View {
    let username: String

    var body: some View {
        Text(String(username.prefix(1)).uppercased())
            .font(.title3.bold())
            .foregroundStyle(ArcadeTheme.deepInk)
            .frame(width: 46, height: 46)
            .background(ArcadeTheme.lilac, in: Circle())
            .accessibilityHidden(true)
    }
}

private struct ChallengeCard: View {
    let challenge: Challenge
    let currentUserID: String
    let play: () -> Void

    private var mine: ChallengePerformance? {
        challenge.performances.first { $0.userID == currentUserID }
    }

    private var theirs: ChallengePerformance? {
        challenge.performances.first { $0.userID != currentUserID }
    }

    private var outcomeText: String {
        switch ChallengePolicy.outcome(for: challenge) {
        case .winner(let userID): userID == currentUserID ? "Brilliant work" : "A close match"
        case .tie: "Perfectly even"
        case .noWinner: "Expired without a winner"
        case .incomplete: "Match in progress"
        }
    }

    private var resultsRevealed: Bool {
        challenge.status == .completed || challenge.status == .expired
    }

    var body: some View {
        ArcadeCard {
            VStack(spacing: 15) {
                HStack {
                    Label(challenge.accent.displayName, systemImage: "waveform")
                        .font(.subheadline.bold())
                        .foregroundStyle(ArcadeTheme.mint)
                    Spacer()
                    Text(challenge.status.rawValue.uppercased())
                        .font(.caption2.bold())
                        .tracking(1)
                        .foregroundStyle(ArcadeTheme.gold)
                }
                Text(outcomeText)
                    .font(.title2.bold())
                    .fontDesign(.serif)
                HStack(spacing: 28) {
                    scoreColumn(
                        label: "YOU",
                        score: mine.map { ChallengePolicy.averageScore(for: $0, in: challenge) },
                        tint: ArcadeTheme.mint
                    )
                    Text("VS")
                        .font(.caption.bold())
                        .foregroundStyle(ArcadeTheme.muted)
                    scoreColumn(
                        label: "FRIEND",
                        score: resultsRevealed
                            ? theirs.map { ChallengePolicy.averageScore(for: $0, in: challenge) }
                            : nil,
                        tint: ArcadeTheme.lilac
                    )
                }
                if challenge.status == .active || challenge.status == .pending {
                    HStack {
                        Text("Expires \(challenge.expiresAt, style: .relative)")
                            .font(.caption)
                            .foregroundStyle(ArcadeTheme.muted)
                        Spacer()
                        Button("Play", action: play)
                            .font(.subheadline.bold())
                            .foregroundStyle(ArcadeTheme.deepInk)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 9)
                            .background(ArcadeTheme.mint, in: Capsule())
                    }
                }
            }
        }
    }

    private func scoreColumn(label: String, score: Double?, tint: Color) -> some View {
        VStack(spacing: 4) {
            Text(score.map { "\(Int($0.rounded()))" } ?? "—")
                .font(.largeTitle.bold().monospacedDigit())
                .foregroundStyle(tint)
            Text(label)
                .font(.caption.bold())
                .tracking(1)
                .foregroundStyle(ArcadeTheme.muted)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct AddFriendSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppModel.self) private var appModel
    @State private var query = ""

    var body: some View {
        NavigationStack {
            ZStack {
                ArcadeBackground()
                VStack(alignment: .leading, spacing: 20) {
                    Text("Add a friend")
                        .font(.largeTitle.bold())
                        .fontDesign(.serif)
                    Text("Enter their username or six-character invite code.")
                        .foregroundStyle(ArcadeTheme.muted)
                    TextField("username or invite code", text: $query)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .padding(16)
                        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 16))
                    Button("Send request") {
                        Task {
                            await appModel.sendFriendRequest(query: query)
                            if appModel.presentedError == nil { dismiss() }
                        }
                    }
                    .buttonStyle(ArcadePrimaryButtonStyle(tint: ArcadeTheme.mint))
                    .disabled(query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    Spacer()
                }
                .padding(22)
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium])
        .preferredColorScheme(.dark)
    }
}
