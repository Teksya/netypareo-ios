import Foundation
import NetypareoKit

/// Dates affichées en français, à l'heure de Paris (celle de NetYParéo).
@MainActor
private var formatters: [String: DateFormatter] = [:]

extension Date {
    /// Motif `DateFormatter`, ex. "EEEE d MMMM", "HH:mm".
    @MainActor
    func fr(_ pattern: String) -> String {
        if let formatter = formatters[pattern] { return formatter.string(from: self) }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "fr_FR")
        formatter.timeZone = Calendar.paris.timeZone
        formatter.dateFormat = pattern
        formatters[pattern] = formatter
        return formatter.string(from: self)
    }

    /// "08:00"
    @MainActor var hm: String { fr("HH:mm") }

    /// Minuit (heure de Paris) du même jour.
    var startOfDay: Date { Calendar.paris.startOfDay(for: self) }

    func adding(days: Int) -> Date { Calendar.paris.date(byAdding: .day, value: days, to: self)! }

    func isSameDay(as other: Date) -> Bool { Calendar.paris.isDate(self, inSameDayAs: other) }
}

extension String {
    /// "lundi" -> "Lundi"
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

/// "1 h 30", "45 min"
func durationText(_ seconds: TimeInterval) -> String {
    let minutes = Int(seconds / 60)
    let h = minutes / 60, m = minutes % 60
    if h == 0 { return "\(m) min" }
    return m == 0 ? "\(h) h" : "\(h) h \(String(format: "%02d", m))"
}
