import BackgroundTasks
import Foundation
import NetypareoKit

/// Synchronisation du planning app fermée. iOS décide seul du moment : 15 minutes est un minimum.
enum BackgroundSync {
    static let task = "planning-sync"

    static func schedule() {
        let request = BGAppRefreshTaskRequest(identifier: task)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }

    static func cancel() {
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: task)
    }

    /// Relit le flux iCal, enregistre, notifie les changements et met à jour l'agenda.
    static func run() async {
        guard UserDefaults.standard.object(forKey: Keys.alerts) as? Bool ?? true else { return }
        schedule()
        guard let url = Keychain.get(Keys.ical), let profile = PlanningStore.profile else { return }
        do {
            let ics = try await NetypareoClient().getPublicText(url)
            let fresh = parseIcal(ics, codeApprenant: profile.codeApprenant)
            let changes = try PlanningStore.save(fresh)
            await PlanningNotifications.show(changes)
            await CalendarMirror.sync(fresh)
        } catch {
            print("Synchronisation en arrière-plan : \(error)")
        }
    }
}
