import SwiftUI
import NetypareoKit

/// Calendrier de formation : l'année jour par jour, au centre ou en entreprise.
struct AlternanceView: View {
    @Environment(AppState.self) private var app

    var body: some View {
        CachedContent(load: { app.alternance() }) { alternance, status in
            AlternanceContent(alternance: alternance, status: status)
        }
        .navigationTitle("Alternance")
    }
}

private struct DayStyle {
    var color: Color
    var label: String
    var icon: String
}

private func dayStyle(_ kind: DayKind) -> DayStyle {
    switch kind {
    case .centre: DayStyle(color: .indigo, label: "Au centre", icon: "graduationcap.fill")
    case .entreprise: DayStyle(color: .orange, label: "En entreprise", icon: "briefcase.fill")
    case .off: DayStyle(color: .gray, label: "Indisponible", icon: "calendar.badge.minus")
    }
}

private struct AlternanceContent: View {
    let alternance: Alternance
    let status: CacheStatus
    /// On ne descend au mois en cours qu'une fois, pas à chaque mise à jour.
    @State private var scrolled = false

    var body: some View {
        let dates = alternance.days.keys.sorted()
        if let first = dates.first, let last = dates.last {
            let today = Date().startOfDay
            let allMonths = months(from: first, to: last)
            let thisMonth = monthStart(today)
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        OfflineBanner(status: status)
                        NowCard(days: alternance.days, today: today)
                        Legend(alternance: alternance)
                        ForEach(allMonths, id: \.self) { month in
                            MonthGrid(month: month, days: alternance.days, today: today)
                                .id(month)
                        }
                    }
                    .padding()
                }
                .onAppear {
                    // Inutile si le mois en cours est déjà visible sous le résumé.
                    guard !scrolled, let index = allMonths.firstIndex(of: thisMonth), index >= 2 else { return }
                    scrolled = true
                    proxy.scrollTo(thisMonth, anchor: .top)
                }
            }
            .navigationSubtitle("Du \(first.fr("d MMM yyyy")) au \(last.fr("d MMM yyyy"))")
            .refreshable { await refresh() }
        } else {
            ScrollView {
                OfflineBanner(status: status)
                    .padding()
                ContentUnavailableView("Calendrier vide", systemImage: "calendar",
                                       description: Text("Le CFA n'a pas encore saisi ton calendrier de formation."))
            }
            .refreshable { await refresh() }
        }
    }

    private func refresh() async {
        await status.refresh()
    }

    private func monthStart(_ date: Date) -> Date {
        Calendar.paris.dateInterval(of: .month, for: date)?.start ?? date.startOfDay
    }

    private func months(from first: Date, to last: Date) -> [Date] {
        var result: [Date] = []
        var month = monthStart(first)
        while month <= last {
            result.append(month)
            guard let next = Calendar.paris.date(byAdding: .month, value: 1, to: month) else { break }
            month = next
        }
        return result
    }
}

/// Où l'on est aujourd'hui, et quand ça change.
private struct NowCard: View {
    let days: [Date: DayKind]
    let today: Date

    var body: some View {
        let dates = days.keys.filter { $0 >= today }.sorted()
        // Aujourd'hui, ou le prochain jour renseigné (le week-end, c'est le lundi).
        if let current = dates.first, let kind = days[current] {
            let style = dayStyle(kind)
            let change = dates.first { days[$0] != kind && days[$0] != .off }
            HStack(spacing: 16) {
                Image(systemName: style.icon)
                    .font(.title2)
                    .foregroundStyle(.white)
                    .frame(width: 52, height: 52)
                    .background(style.color.gradient, in: .circle)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(current == today ? "Aujourd'hui" : current.fr("EEEE d MMMM").capitalizedFirst)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text(style.label)
                        .font(.title3.bold())
                    if let change {
                        Text(changeText(change, kind: days[change]))
                            .font(.subheadline)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding()
            .background(style.color.opacity(0.15), in: .rect(cornerRadius: 24))
            .accessibilityElement(children: .combine)
        }
    }

    private func changeText(_ change: Date, kind: DayKind?) -> String {
        let what = kind == .centre ? "Retour au centre" : "En entreprise"
        let gap = Calendar.paris.dateComponents([.day], from: today, to: change).day ?? 0
        let when = gap <= 0 ? "aujourd'hui" : gap == 1 ? "demain" : "le \(change.fr("EEEE d MMMM"))"
        return "\(what) \(when)"
    }
}

/// Nombre de jours de chaque type sur l'année.
private struct Legend: View {
    let alternance: Alternance

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            ForEach([DayKind.centre, .entreprise, .off], id: \.self) { kind in
                let n = alternance.count(kind)
                if n > 0 {
                    let style = dayStyle(kind)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(n)")
                            .font(.title2.bold())
                        Text(label(kind, n))
                            .font(.caption)
                    }
                    .foregroundStyle(kind == .off ? Color.secondary : style.color)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(12)
                    .background(style.color.opacity(0.15), in: .rect(cornerRadius: 16))
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func label(_ kind: DayKind, _ n: Int) -> String {
        let jours = n > 1 ? "jours" : "jour"
        return switch kind {
        case .centre: "\(jours) au centre"
        case .entreprise: "\(jours) en entreprise"
        case .off: "\(jours) indisponible\(n > 1 ? "s" : "")"
        }
    }
}

private struct MonthGrid: View {
    let month: Date
    let days: [Date: DayKind]
    let today: Date

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)

    var body: some View {
        // Semaine du lundi au dimanche : weekday vaut 1 le dimanche.
        let offset = (Calendar.paris.component(.weekday, from: month) + 5) % 7
        let count = Calendar.paris.range(of: .day, in: .month, for: month)?.count ?? 30
        VStack(alignment: .leading, spacing: 8) {
            Text(month.fr("MMMM yyyy").capitalizedFirst)
                .font(.headline)
                .padding(.top, 8)
            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(["Lu", "Ma", "Me", "Je", "Ve", "Sa", "Di"], id: \.self) { name in
                    Text(name)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
                ForEach(0..<(offset + count), id: \.self) { index in
                    if index < offset {
                        Color.clear.frame(height: 40)
                    } else {
                        let day = month.adding(days: index - offset)
                        DayCell(day: day, number: index - offset + 1, kind: days[day], isToday: day == today)
                    }
                }
            }
        }
    }
}

private struct DayCell: View {
    let day: Date
    let number: Int
    let kind: DayKind?
    let isToday: Bool

    var body: some View {
        let style = kind.map(dayStyle)
        Text("\(number)")
            .font(.subheadline)
            .fontWeight(isToday ? .heavy : .regular)
            .strikethrough(kind == .off)
            .foregroundStyle(kind == .off ? Color.secondary : style?.color ?? Color.secondary)
            .frame(maxWidth: .infinity, minHeight: 40)
            .background(style?.color.opacity(0.18) ?? .clear, in: .rect(cornerRadius: 10))
            .overlay {
                if isToday {
                    RoundedRectangle(cornerRadius: 10).strokeBorder(.tint, lineWidth: 2.5)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(day.fr("EEEE d MMMM") + (style.map { ", " + $0.label.lowercased() } ?? ""))
    }
}
