import SwiftUI

@main
struct AccentArcadeApp: App {
    @State private var appModel: AppModel

    init() {
        let services = SupabaseBootstrap.configuredClient()
            .map(SupabaseServiceFactory.makeLive(configuration:)) ?? AppServices.fixtures()
        _appModel = State(initialValue: AppModel(services: services))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(appModel)
                .preferredColorScheme(.dark)
                .task { await appModel.bootstrap() }
        }
    }
}
