import EventKit
import Foundation
import NetypareoKit

/// Copie du planning dans un calendrier « NetYParéo+ » (iCloud ou « Sur mon iPhone »), visible dans l'app Calendrier.
///
/// On retient, pour chaque séance, l'événement créé et une empreinte de son contenu : à chaque
/// synchronisation, seuls les cours ajoutés, modifiés ou retirés touchent le calendrier.
@MainActor
enum CalendarMirror {
    private static let enabledKey = "calendarMirror"
    private static let calendarKey = "calendarMirrorId"
    private static let eventsKey = "calendarMirrorEvents"
    private static let name = "NetYParéo+"
    private static let store = EKEventStore()

    static var enabled: Bool { UserDefaults.standard.bool(forKey: enabledKey) }

    /// Crée le calendrier et y copie le planning. Renvoie false si l'accès est refusé.
    static func enable(_ seances: [Seance]) async -> Bool {
        guard (try? await store.requestFullAccessToEvents()) == true else { return false }
        UserDefaults.standard.set(true, forKey: enabledKey)
        await sync(seances)
        return true
    }

    /// Supprime le calendrier « NetYParéo+ » et tous ses cours. Les autres calendriers ne sont jamais touchés.
    static func disable() {
        let defaults = UserDefaults.standard
        defaults.set(false, forKey: enabledKey)
        let id = defaults.string(forKey: calendarKey)
        defaults.removeObject(forKey: calendarKey)
        defaults.removeObject(forKey: eventsKey)
        if let id, let calendar = store.calendar(withIdentifier: id) {
            try? store.removeCalendar(calendar, commit: true)
        }
    }

    static func sync(_ seances: [Seance]) async {
        guard enabled, EKEventStore.authorizationStatus(for: .event) == .fullAccess,
              let calendar = ensureCalendar() else { return }
        let defaults = UserDefaults.standard
        var known = (defaults.dictionary(forKey: eventsKey) as? [String: [String]]) ?? [:]
        var next: [String: [String]] = [:]
        for s in seances {
            let stamp = fingerprint(s)
            let existing = known.removeValue(forKey: s.uid)
            if let existing, existing.count == 2, existing[1] == stamp {
                next[s.uid] = existing
                continue
            }
            if let existing { delete(existing[0]) }
            let event = EKEvent(eventStore: store)
            event.calendar = calendar
            event.title = capitalizeWords(s.subject)
            event.startDate = s.start
            event.endDate = s.end
            event.location = s.room.isEmpty ? nil : s.room
            event.notes = [s.teachers.isEmpty ? nil : "Formateur : \(s.teachers)",
                           s.group.isEmpty ? nil : "Groupe : \(s.group)"].compactMap { $0 }.joined(separator: "\n")
            if (try? store.save(event, span: .thisEvent, commit: false)) != nil, let id = event.eventIdentifier {
                next[s.uid] = [id, stamp]
            }
        }
        // Ce qui reste dans `known` n'est plus au planning.
        for gone in known.values { delete(gone[0]) }
        try? store.commit()
        defaults.set(next, forKey: eventsKey)
    }

    private static func ensureCalendar() -> EKCalendar? {
        let defaults = UserDefaults.standard
        if let id = defaults.string(forKey: calendarKey), let calendar = store.calendar(withIdentifier: id) { return calendar }
        // Calendrier supprimé à la main (ou réinstallation) : on repart de zéro.
        let calendar = EKCalendar(for: .event, eventStore: store)
        calendar.title = name
        calendar.cgColor = CGColor(red: 0x6D / 255, green: 0x5B / 255, blue: 0xF7 / 255, alpha: 1)
        calendar.source = store.defaultCalendarForNewEvents?.source
            ?? store.sources.first { $0.sourceType == .local }
        guard calendar.source != nil, (try? store.saveCalendar(calendar, commit: true)) != nil else { return nil }
        defaults.set(calendar.calendarIdentifier, forKey: calendarKey)
        defaults.removeObject(forKey: eventsKey)
        return calendar
    }

    private static func delete(_ eventId: String) {
        if let event = store.event(withIdentifier: eventId) { try? store.remove(event, span: .thisEvent, commit: false) }
    }

    private static func fingerprint(_ s: Seance) -> String {
        [s.subject, "\(s.start.timeIntervalSince1970)", "\(s.end.timeIntervalSince1970)", s.room, s.teachers, s.group]
            .joined(separator: "|")
    }
}
