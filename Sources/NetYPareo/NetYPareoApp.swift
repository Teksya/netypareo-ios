import SwiftUI
import UserNotifications

@main
struct NetYPareoApp: App {
    @State private var app = AppState.shared
    @Environment(\.scenePhase) private var scenePhase

    init() {
        UNUserNotificationCenter.current().delegate = NotificationDelegate.shared
    }

    var body: some Scene {
        WindowGroup {
            Group {
                switch app.status {
                case .loading: ProgressView()
                case .loggedOut: LoginView()
                case .loggedIn: RootView()
                }
            }
            .animation(.smooth, value: app.status)
            .environment(app)
            .tint(.indigo)
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active, app.status == .loggedIn else { return }
            app.reloadCache()
            Task { await app.sync() }
        }
        .backgroundTask(.appRefresh(BackgroundSync.task)) {
            await BackgroundSync.run()
        }
    }
}

/// Les cinq onglets. La barre d'onglets Liquid Glass se réduit au défilement.
struct RootView: View {
    @Environment(AppState.self) private var app

    var body: some View {
        @Bindable var app = app
        TabView(selection: $app.tab) {
            Tab("Planning", systemImage: "calendar", value: AppTab.planning) { PlanningView() }
            Tab("Travail", systemImage: "checklist", value: AppTab.travail) { TravailView() }
            Tab("Cahier", systemImage: "book.closed", value: AppTab.cahier) { CahierView() }
            Tab("Absences", systemImage: "calendar.badge.minus", value: AppTab.absences) { AbsencesView() }
            Tab("Plus", systemImage: "square.grid.2x2", value: AppTab.plus) { PlusView() }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
    }
}
