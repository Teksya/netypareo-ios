import SwiftUI

@main
struct NetYPareoApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
        }
    }
}

enum AppTab: Hashable {
    case planning, travail, cahier, absences, plus
}

/// Les cinq onglets de l'app Flutter. La barre d'onglets Liquid Glass se réduit au défilement.
struct RootView: View {
    @State private var tab: AppTab = .planning

    var body: some View {
        TabView(selection: $tab) {
            Tab("Planning", systemImage: "calendar", value: AppTab.planning) { placeholder("Planning") }
            Tab("Travail", systemImage: "checklist", value: AppTab.travail) { placeholder("Travail à faire") }
            Tab("Cahier", systemImage: "book.closed", value: AppTab.cahier) { placeholder("Cahier de textes") }
            Tab("Absences", systemImage: "calendar.badge.minus", value: AppTab.absences) { placeholder("Absences") }
            Tab("Plus", systemImage: "square.grid.2x2", value: AppTab.plus) { placeholder("Plus") }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
    }

    // Écrans à porter depuis l'app Flutter (lib/ui/).
    private func placeholder(_ title: String) -> some View {
        NavigationStack {
            ContentUnavailableView(title, systemImage: "hammer", description: Text("Bientôt"))
                .navigationTitle(title)
        }
    }
}
