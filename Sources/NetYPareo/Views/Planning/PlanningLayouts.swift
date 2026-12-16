import SwiftUI
import NetypareoKit

// MARK: - Jour

/// Les cours d'un jour en cartes, avec les pauses entre deux cours.
struct PlanningDayPage: View {
    let day: Date
    let open: @MainActor (Seance) -> Void
    @Environment(AppState.self) private var app

    var body: some View {
        let seances = app.seances(on: day).sorted { $0.start < $1.start }
        ScrollView {
            if seances.isEmpty {
                emptyDay
            } else {
                LazyVStack(spacing: 12) {
                    ForEach(Array(seances.enumerated()), id: \.element.uid) { i, seance in
                        if i > 0 {
                            let gap = seance.start.timeIntervalSince(seances[i - 1].end)
                            if gap >= 30 * 60 { BreakRow(duration: gap) }
                        }
                        CourseCard(seance: seance) { open(seance) }
                    }
                }
                .padding(.horizontal)
                .padding(.vertical, 12)
            }
        }
        .refreshable { [app] in await app.sync(force: true) }
    }

    private var emptyDay: some View {
        let weekend = Calendar.paris.isDateInWeekend(day)
        let title: String = weekend ? "Week-end" : "Pas de cours au centre"
        return ContentUnavailableView(title, systemImage: weekend ? "sofa" : "briefcase",
                                      description: weekend ? nil : Text("Journée en entreprise ou libre."))
            .padding(.top, 60)
    }
}

private struct BreakRow: View {
    let duration: TimeInterval

    var body: some View {
        HStack(spacing: 12) {
            Rectangle().fill(.separator).frame(height: 1)
            Label("Pause \(durationText(duration))", systemImage: "cup.and.saucer")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize()
            Rectangle().fill(.separator).frame(height: 1)
        }
        .padding(.vertical, 2)
    }
}

/// Carte d'un cours (vues Jour et Liste). Le cours en cours est entouré, avec sa progression.
private struct CourseCard: View {
    let seance: Seance
    let action: @MainActor () -> Void

    var body: some View {
        let color = subjectColor(seance.subject)
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        // Fait avancer la barre de progression du cours en cours.
        TimelineView(.everyMinute) { context in
            let now = context.date
            let ongoing = seance.start <= now && now < seance.end
            Button {
                action()
            } label: {
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(seance.start.hm).font(.title3.bold())
                        Text(seance.end.hm).font(.subheadline).foregroundStyle(.secondary)
                    }
                    .monospacedDigit()
                    .frame(width: 60, alignment: .leading)
                    RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 4)
                    VStack(alignment: .leading, spacing: 4) {
                        if ongoing {
                            Text("En cours")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background(color, in: .capsule)
                        }
                        Text(capitalizeWords(seance.subject))
                            .font(.headline)
                            .multilineTextAlignment(.leading)
                        Group {
                            if !seance.teachers.isEmpty { Label(seance.teachers, systemImage: "person") }
                            if !seance.room.isEmpty { Label(seance.room, systemImage: "mappin.and.ellipse") }
                        }
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        if ongoing {
                            ProgressView(value: now.timeIntervalSince(seance.start), total: seance.duration)
                                .tint(color)
                                .padding(.top, 6)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(16)
                .background(color.opacity(0.14), in: shape)
                .overlay {
                    if ongoing { shape.strokeBorder(color, lineWidth: 2) }
                }
                .contentShape(shape)
            }
            .buttonStyle(.plain)
            .opacity(now >= seance.end ? 0.6 : 1)
        }
    }
}

// MARK: - Grille horaire (3 jours, semaine)

/// Les jours côte à côte, les heures en colonne : chaque cours est un bloc placé à son horaire.
struct PlanningGrid: View {
    let days: [Date]
    /// Colonnes étroites (semaine) : matières abrégées.
    let compact: Bool
    let open: @MainActor (Seance) -> Void
    /// Appui sur l'en-tête d'un jour : ouvre ce jour en vue Jour.
    let openDay: @MainActor (Date) -> Void
    @Environment(AppState.self) private var app

    private let gutter: CGFloat = 34
    private let headerHeight: CGFloat = 56

    var body: some View {
        let byDay = days.map { app.seances(on: $0) }
        let hours = hourRange(byDay.flatMap { $0 })
        let count = hours.last - hours.first
        GeometryReader { geo in
            // Toute la plage tient à l'écran si possible, sinon la grille défile.
            let hourHeight = max(44, (geo.size.height - headerHeight - 26) / CGFloat(count))
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    Color.clear.frame(width: gutter)
                    ForEach(days, id: \.self) { day in
                        GridDayHeader(day: day) { openDay(day) }
                            .frame(maxWidth: .infinity)
                    }
                }
                .padding(.trailing, 4)
                .frame(height: headerHeight)
                ScrollView {
                    ZStack(alignment: .topLeading) {
                        ForEach(0...count, id: \.self) { h in
                            Rectangle()
                                .fill(.separator)
                                .frame(height: 1)
                                .padding(.leading, gutter)
                                .offset(y: CGFloat(h) * hourHeight)
                            Text("\(hours.first + h)h")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .frame(width: gutter)
                                .offset(y: CGFloat(h) * hourHeight - 7)
                        }
                        HStack(spacing: 0) {
                            ForEach(days.indices, id: \.self) { i in
                                GridDayColumn(seances: byDay[i], isToday: days[i].isSameDay(as: .now),
                                              firstHour: hours.first, hourHeight: hourHeight,
                                              compact: compact, open: open)
                            }
                        }
                        .padding(.leading, gutter)
                        .padding(.trailing, 4)
                    }
                    .frame(height: hourHeight * CGFloat(count))
                    // Place pour les libellés de la première et de la dernière heure.
                    .padding(.top, 10)
                    .padding(.bottom, 16)
                }
                .refreshable { [app] in await app.sync(force: true) }
            }
        }
    }
}

/// Plage horaire : 8 h - 17 h au moins, élargie si un cours déborde.
private func hourRange(_ seances: [Seance]) -> (first: Int, last: Int) {
    var first = 8, last = 17
    for seance in seances {
        let start = Calendar.paris.component(.hour, from: seance.start)
        let end = Calendar.paris.dateComponents([.hour, .minute], from: seance.end)
        first = min(first, start)
        last = max(last, (end.hour ?? 0) + ((end.minute ?? 0) > 0 ? 1 : 0))
    }
    return (first, last)
}

/// Cours qui se chevauchent : côte à côte dans la colonne, chacun dans sa voie.
private func laneLayout(_ seances: [Seance]) -> (index: [String: Int], count: Int) {
    var ends: [Date] = []
    var index: [String: Int] = [:]
    for seance in seances.sorted(by: { $0.start < $1.start }) {
        if let lane = ends.firstIndex(where: { $0 <= seance.start }) {
            ends[lane] = seance.end
            index[seance.uid] = lane
        } else {
            index[seance.uid] = ends.count
            ends.append(seance.end)
        }
    }
    return (index, max(1, ends.count))
}

private struct GridDayHeader: View {
    let day: Date
    let action: @MainActor () -> Void

    var body: some View {
        let isToday = day.isSameDay(as: .now)
        Button {
            action()
        } label: {
            VStack(spacing: 2) {
                Text(day.fr("EEEEEE").uppercased())
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(isToday ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                Text(day.fr("d"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(isToday ? Color.white : Color.primary)
                    .frame(width: 30, height: 30)
                    .background {
                        if isToday { Circle().fill(.tint) }
                    }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(day.fr("EEEE d MMMM"))
        .accessibilityHint("Ouvre ce jour")
    }
}

private struct GridDayColumn: View {
    let seances: [Seance]
    let isToday: Bool
    let firstHour: Int
    let hourHeight: CGFloat
    let compact: Bool
    let open: @MainActor (Seance) -> Void

    var body: some View {
        let lanes = laneLayout(seances)
        GeometryReader { geo in
            let laneWidth = geo.size.width / CGFloat(lanes.count)
            ZStack(alignment: .topLeading) {
                ForEach(seances, id: \.uid) { seance in
                    GridBlock(seance: seance, compact: compact) { open(seance) }
                        .frame(width: max(0, laneWidth - 4), height: max(20, y(seance.end) - y(seance.start) - 2))
                        .offset(x: CGFloat(lanes.index[seance.uid] ?? 0) * laneWidth + 2, y: y(seance.start) + 1)
                }
                if isToday {
                    // Ligne « maintenant », avancée chaque minute.
                    TimelineView(.everyMinute) { context in
                        let now = y(context.date)
                        if now >= 0 && now <= geo.size.height {
                            HStack(spacing: 0) {
                                Circle().fill(.red).frame(width: 8, height: 8)
                                Rectangle().fill(.red).frame(height: 2)
                            }
                            .offset(x: -4, y: now - 4)
                            .allowsHitTesting(false)
                        }
                    }
                }
            }
        }
        .background {
            if isToday { Rectangle().fill(.tint).opacity(0.06) }
        }
        .overlay(alignment: .leading) {
            Rectangle().fill(.separator).frame(width: 1)
        }
    }

    private func y(_ date: Date) -> CGFloat {
        let time = Calendar.paris.dateComponents([.hour, .minute], from: date)
        return (CGFloat((time.hour ?? 0) - firstHour) + CGFloat(time.minute ?? 0) / 60) * hourHeight
    }
}

private struct GridBlock: View {
    let seance: Seance
    let compact: Bool
    let action: @MainActor () -> Void

    var body: some View {
        let color = subjectColor(seance.subject)
        let shape = RoundedRectangle(cornerRadius: compact ? 8 : 12, style: .continuous)
        TimelineView(.everyMinute) { context in
            let ongoing = seance.start <= context.date && context.date < seance.end
            Button {
                action()
            } label: {
                HStack(spacing: 0) {
                    Rectangle().fill(color).frame(width: 3)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(seance.start.hm)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Text(compact ? shortSubject(seance.subject) : capitalizeWords(seance.subject))
                            .font(compact ? Font.caption.weight(.bold) : Font.footnote.weight(.bold))
                        if !room.isEmpty {
                            Text(room)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                        }
                    }
                    .padding(compact ? 3 : 5)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
                // Fond opaque sous la teinte : les lignes des heures ne transparaissent pas.
                .background(color.opacity(0.18))
                .background(Color(.systemBackground))
                .clipShape(shape)
                .overlay {
                    if ongoing { shape.strokeBorder(color, lineWidth: 2) }
                }
                .contentShape(shape)
            }
            .buttonStyle(.plain)
            .opacity(context.date >= seance.end ? 0.55 : 1)
            .accessibilityLabel(accessibilityText)
        }
    }

    /// « (CITE) POLYNESIE » : en colonne étroite, seule la salle compte, le site est toujours le même.
    private var room: String {
        compact ? seance.room.replacingOccurrences(of: #"^\([^)]*\)\s*"#, with: "", options: .regularExpression) : seance.room
    }

    private var accessibilityText: String {
        let text = "\(capitalizeWords(seance.subject)), \(seance.start.hm) à \(seance.end.hm)"
        return seance.room.isEmpty ? text : "\(text), salle \(seance.room)"
    }
}

// MARK: - Liste

/// Tous les cours à venir à la suite, un en-tête par jour. Les jours ouvrés sans cours
/// (entreprise, vacances) sont résumés entre deux jours de cours.
struct PlanningList: View {
    let open: @MainActor (Seance) -> Void
    @Environment(AppState.self) private var app

    var body: some View {
        let groups = upcoming
        Group {
            if groups.isEmpty {
                ScrollView {
                    ContentUnavailableView("Aucun cours à venir", systemImage: "calendar.badge.checkmark",
                                           description: Text("Tire vers le bas pour synchroniser."))
                        .padding(.top, 60)
                }
            } else {
                List {
                    ForEach(groups.indices, id: \.self) { i in
                        if i > 0, let free = freeDays(after: groups[i - 1].day, before: groups[i].day) {
                            Section {
                                FreeDaysRow(label: free)
                                    .listRowSeparator(.hidden)
                                    .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                            }
                        }
                        Section {
                            ForEach(groups[i].seances, id: \.uid) { seance in
                                CourseCard(seance: seance) { open(seance) }
                                    .listRowSeparator(.hidden)
                                    .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                            }
                        } header: {
                            ListDayHeader(day: groups[i].day)
                        }
                    }
                }
                .listStyle(.plain)
            }
        }
        .refreshable { [app] in await app.sync(force: true) }
    }

    /// Cours d'aujourd'hui et des jours suivants, regroupés par jour.
    private var upcoming: [(day: Date, seances: [Seance])] {
        let today = Date().startOfDay
        let byDay = Dictionary(grouping: app.seances.filter { $0.start >= today }, by: { $0.start.startOfDay })
        return byDay.keys.sorted().map { day in
            (day: day, seances: byDay[day, default: []].sorted { $0.start < $1.start })
        }
    }

    /// Jours ouvrés sans cours entre deux jours de cours.
    private func freeDays(after previous: Date, before next: Date) -> String? {
        var free: [Date] = []
        var day = previous.adding(days: 1)
        while day < next {
            if !Calendar.paris.isDateInWeekend(day) { free.append(day) }
            day = day.adding(days: 1)
        }
        guard let first = free.first, let last = free.last else { return nil }
        return free.count == 1
            ? "Pas de cours au centre le \(first.fr("EEE d MMM"))"
            : "Pas de cours au centre du \(first.fr("EEE d MMM")) au \(last.fr("EEE d MMM"))"
    }
}

private struct ListDayHeader: View {
    let day: Date

    var body: some View {
        HStack(spacing: 8) {
            Text(day.fr("EEEE d MMMM").capitalizedFirst)
                .font(.headline)
                .foregroundStyle(.primary)
            if let relative {
                Text(relative)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tint)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background {
                        Capsule().fill(.tint).opacity(0.15)
                    }
            }
        }
        .textCase(nil)
    }

    private var relative: String? {
        if day.isSameDay(as: .now) { return "Aujourd'hui" }
        if day.isSameDay(as: Date().adding(days: 1)) { return "Demain" }
        return nil
    }
}

private struct FreeDaysRow: View {
    let label: String

    var body: some View {
        Label(label, systemImage: "briefcase")
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}
