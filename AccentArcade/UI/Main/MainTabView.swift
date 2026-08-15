import SwiftUI

struct MainTabView: View {
    @State private var selection = 0

    init() {
        let appearance = UITabBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = UIColor(ArcadeTheme.deepInk)
        appearance.stackedLayoutAppearance.normal.iconColor = UIColor(ArcadeTheme.muted)
        appearance.stackedLayoutAppearance.normal.titleTextAttributes = [
            .foregroundColor: UIColor(ArcadeTheme.muted)
        ]
        appearance.stackedLayoutAppearance.selected.iconColor = UIColor(ArcadeTheme.mint)
        appearance.stackedLayoutAppearance.selected.titleTextAttributes = [
            .foregroundColor: UIColor(ArcadeTheme.mint)
        ]
        UITabBar.appearance().standardAppearance = appearance
        UITabBar.appearance().scrollEdgeAppearance = appearance
    }

    var body: some View {
        TabView(selection: $selection) {
            NavigationStack { LearnView() }
                .tabItem { Label("Learn", systemImage: "book.fill") }
                .tag(0)

            NavigationStack { FriendsView() }
                .tabItem { Label("Friends", systemImage: "person.2.fill") }
                .tag(1)

            NavigationStack { ProfileView() }
                .tabItem { Label("Profile", systemImage: "person.crop.circle.fill") }
                .tag(2)
        }
        .tint(ArcadeTheme.mint)
    }
}

