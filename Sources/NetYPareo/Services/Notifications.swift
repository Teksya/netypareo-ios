import Foundation
import UserNotifications
import NetypareoKit

/// Ce qu'une notification demande d'ouvrir : un jour du planning, et la séance si elle existe encore.
struct OpenRequest: Equatable, Sendable {
    var day: Date
    var uid: String?
}

/// Notifications locales des changements de planning.
enum PlanningNotifications {
    /// Au-delà, une seule notification résume tout (rentrée, nouveau semestre...).
    private static let maxDetailed = 4

    @discardableResult
    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound])) ?? false
    }

    @MainActor
    static func show(_ changes: [SeanceChange]) async {
        guard !changes.isEmpty else { return }
        if changes.count > maxDetailed {
            await post(id: "planning-summary", title: "\(changes.count) changements dans ton planning",
                       body: summary(changes), open: OpenRequest(day: changes[0].seance.start))
            return
        }
        for change in changes {
            let (title, body) = describe(change)
            await post(id: "seance-\(change.seance.uid)", title: title, body: body,
                       open: OpenRequest(day: change.seance.start, uid: change.kind == .removed ? nil : change.seance.uid))
        }
    }

    private static func post(id: String, title: String, body: String, open: OpenRequest) async {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.threadIdentifier = "planning"
        content.userInfo = ["day": open.day.timeIntervalSince1970, "uid": open.uid ?? ""]
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: nil))
    }

    static func openRequest(from userInfo: [AnyHashable: Any]) -> OpenRequest? {
        guard let day = userInfo["day"] as? TimeInterval else { return nil }
        let uid = userInfo["uid"] as? String
        return OpenRequest(day: Date(timeIntervalSince1970: day), uid: uid?.isEmpty == false ? uid : nil)
    }

    private static func summary(_ changes: [SeanceChange]) -> String {
        func count(_ kind: SeanceChange.Kind) -> Int { changes.filter { $0.kind == kind }.count }
        let parts = [
            count(.added) > 0 ? "\(count(.added)) ajouté(s)" : nil,
            count(.removed) > 0 ? "\(count(.removed)) retiré(s)" : nil,
            count(.modified) > 0 ? "\(count(.modified)) modifié(s)" : nil,
        ].compactMap { $0 }
        return "Cours \(parts.joined(separator: ", ")). Touche pour voir le planning."
    }

    /// Titre et texte d'une notification.
    @MainActor
    static func describe(_ change: SeanceChange) -> (String, String) {
        let s = change.seance
        let subject = capitalizeWords(s.subject)
        switch change.kind {
        case .added:
            let lines = [when(s), s.room.isEmpty ? nil : "Salle \(s.room)", s.teachers.isEmpty ? nil : s.teachers]
            return ("Cours ajouté : \(subject)", lines.compactMap { $0 }.joined(separator: "\n"))
        case .removed:
            return ("Cours retiré : \(subject)", "\(when(s))\nCe cours n'est plus dans ton planning.")
        case .modified:
            let b = change.before!
            let lines = [
                change.timeChanged ? "Horaire : \(when(b)) → \(when(s))" : when(s),
                change.roomChanged ? "Salle : \(or(b.room)) → \(or(s.room))" : nil,
                change.teachersChanged ? "Formateur : \(or(b.teachers)) → \(or(s.teachers))" : nil,
                change.subjectChanged ? "Matière : \(capitalizeWords(b.subject)) → \(subject)" : nil,
            ]
            return ("Cours modifié : \(subject)", lines.compactMap { $0 }.joined(separator: "\n"))
        }
    }

    private static func or(_ value: String) -> String { value.isEmpty ? "aucun" : value }

    @MainActor
    private static func when(_ s: Seance) -> String { "\(s.start.fr("EEE d MMM")), \(s.start.hm)–\(s.end.hm)" }
}

/// Notifications affichées même app ouverte ; un appui ouvre le cours dans le planning.
final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate, Sendable {
    static let shared = NotificationDelegate()

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async
        -> UNNotificationPresentationOptions { [.banner, .list, .sound] }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard let request = PlanningNotifications.openRequest(from: response.notification.request.content.userInfo) else { return }
        await MainActor.run {
            AppState.shared.tab = .planning
            AppState.shared.openRequest = request
        }
    }
}
