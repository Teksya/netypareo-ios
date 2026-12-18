import SwiftUI
import NetypareoKit

/// Dispositions du planning, au choix dans la barre d'outils (le choix est retenu).
enum PlanningLayout: String, CaseIterable {
    case day, threeDays, week, list

    var label: String {
        switch self {
        case .day: "Jour"
        case .threeDays: "3 jours"
        case .week: "Semaine"
        case .list: "Liste"
        }
    }

    var systemImage: String {
        switch self {
        case .day: "calendar.day.timeline.left"
        case .threeDays: "rectangle.split.3x1"
        case .week: "calendar"
        case .list: "list.bullet"
        }
    }
}

// Pages numérotées depuis un lundi fixe : le défilement horizontal garde des repères stables.
private let origin = parisDate(2024, 1, 1)!
private let dayPages = 0..<3660
private let weekPages = 0..<523
/// Vue 3 jours : page dont le premier jour est `threeAnchor`, on peut glisser dans les deux sens.
private let threeHome = 5000

private func pageOf(_ day: Date) -> Int {
    max(0, Calendar.paris.dateComponents([.day], from: origin, to: day.startOfDay).day ?? 0)
}

private func dayOf(_ page: Int) -> Date { origin.adding(days: page) }

/// Jours ouvrés numérotés depuis l'origine (le week-end compte comme le lundi suivant).
private func workdayOf(_ day: Date) -> Int {
    let page = pageOf(day)
    let week = page / 7, weekday = page % 7
    return weekday >= 5 ? (week + 1) * 5 : week * 5 + weekday
}

private func dateOfWorkday(_ workday: Int) -> Date { dayOf(workday / 5 * 7 + workday % 5) }

private func mondayOf(_ day: Date) -> Date {
    let start = day.startOfDay
    let weekday = Calendar.paris.component(.weekday, from: start) // dimanche = 1
    return start.adding(days: -((weekday + 5) % 7))
}

private struct OpenedSeance: Identifiable {
    let seance: Seance
    var id: String { seance.uid }
}

/// L'onglet Planning : jour, 3 jours, semaine ou liste, avec la fiche de chaque cours.
struct PlanningView: View {
    @Environment(AppState.self) private var app
    @State private var layout: PlanningLayout
    @State private var selected: Date
    @State private var page: Int?
    @State private var threeAnchor: Int
    @State private var opened: OpenedSeance?

    init() {
        // La page de départ doit être connue avant le premier affichage du défilement.
        let layout = PlanningLayout(rawValue: AppState.shared.planningLayout ?? "") ?? .day
        let day = Self.initialDay()
        _layout = State(initialValue: layout)
        _selected = State(initialValue: day)
        _threeAnchor = State(initialValue: workdayOf(day))
        _page = State(initialValue: Self.page(of: day, in: layout))
    }

    var body: some View {
        NavigationStack {
            // Bande des jours au-dessus des pages, pas en safeAreaInset : les pages (défilement vertical
            // dans un défilement horizontal) ne reçoivent pas cette marge, et le premier cours passait dessous.
            VStack(spacing: 0) {
                topInset
                content
            }
                .navigationTitle(title)
                .navigationSubtitle(subtitle)
                .toolbarTitleDisplayMode(.inlineLarge)
                .toolbar { toolbar }
                .sheet(item: $opened) { item in
                    SeanceSheet(seance: item.seance)
                        .presentationDetents([.medium, .large])
                }
        }
        .onChange(of: app.openRequest, initial: true) { _, request in
            if let request { handle(request) }
        }
    }

    // MARK: - Contenu

    @ViewBuilder private var content: some View {
        if app.seances.isEmpty && app.syncing {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if app.seances.isEmpty, let error = app.syncError {
            ContentUnavailableView {
                Label("Planning indisponible", systemImage: "icloud.slash")
            } description: {
                Text(error)
            } actions: {
                Button("Réessayer") { Task { await app.sync(force: true) } }
                    .buttonStyle(.glassProminent)
            }
        } else if layout == .list {
            PlanningList(open: { show($0) })
        } else {
            pager
        }
    }

    private var pager: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(pageRange, id: \.self) { page in
                        pageContent(page)
                            .containerRelativeFrame([.horizontal, .vertical])
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollIndicators(.hidden)
            .scrollPosition(id: $page)
            .onAppear {
                // Filet de sécurité : la position initiale n'est pas toujours appliquée à une pile paresseuse.
                if let page { proxy.scrollTo(page) }
                prefetch()
            }
        }
        .id(layout)
        .onChange(of: page) { _, newPage in
            if let newPage { pageChanged(newPage) }
        }
    }

    @ViewBuilder private func pageContent(_ page: Int) -> some View {
        switch layout {
        case .day:
            PlanningDayPage(day: dayOf(page), open: { show($0) })
        case .threeDays, .week:
            PlanningGrid(days: days(ofPage: page), compact: layout == .week,
                         open: { show($0) }, openDay: { openDay($0) })
        case .list:
            EmptyView()
        }
    }

    @ViewBuilder private var topInset: some View {
        let offline = app.syncError != nil && !app.seances.isEmpty
        if layout == .day || offline {
            VStack(spacing: 8) {
                if layout == .day {
                    WeekStrip(selected: selected,
                              hasCourses: { !app.seances(on: $0).isEmpty },
                              select: { goTo($0) })
                }
                // Planning affiché = version enregistrée : on le signale sans bloquer.
                if offline {
                    Label("Hors ligne : affichage de la dernière synchronisation.", systemImage: "icloud.slash")
                        .font(.footnote)
                        .foregroundStyle(.red)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .glassEffect(.regular, in: .capsule)
                }
            }
            .padding(.bottom, 8)
        }
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        if !showsToday {
            ToolbarItem(placement: .topBarLeading) {
                Button("Aujourd'hui") { goTo(Date().startOfDay) }
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            if app.syncing {
                ProgressView()
            } else {
                Button {
                    Task { await app.sync(force: true) }
                } label: {
                    Label("Synchroniser", systemImage: app.syncError == nil ? "arrow.clockwise" : "exclamationmark.icloud")
                }
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                ForEach(PlanningLayout.allCases, id: \.self) { item in
                    Button {
                        setLayout(item)
                    } label: {
                        Label(item.label, systemImage: item == layout ? "checkmark" : item.systemImage)
                    }
                }
            } label: {
                Label("Disposition : \(layout.label)", systemImage: layout.systemImage)
            }
        }
    }

    // MARK: - Titres

    private var title: String {
        switch layout {
        case .day:
            return selected.isSameDay(as: .now) ? "Aujourd'hui" : selected.fr("EEEE").capitalizedFirst
        case .list:
            return "À venir"
        case .week, .threeDays:
            let days = visibleDays
            guard let first = days.first, let last = days.last else { return "Planning" }
            if Calendar.paris.isDate(first, equalTo: last, toGranularity: .month) {
                return first.fr("MMMM yyyy").capitalizedFirst
            }
            return "\(first.fr("MMM").capitalizedFirst) – \(last.fr("MMM yyyy"))"
        }
    }

    private var subtitle: String {
        switch layout {
        case .day:
            return selected.fr("d MMMM yyyy")
        case .list:
            let count = app.seances.filter { $0.end > .now }.count
            return count == 0 ? "Aucun cours" : "\(count) cours"
        case .week, .threeDays:
            let days = visibleDays
            guard let first = days.first, let last = days.last else { return "" }
            return layout == .week
                ? "Semaine du \(first.fr("d MMM")) au \(last.fr("d MMM"))"
                : "Du \(first.fr("EEE d MMM")) au \(last.fr("EEE d MMM"))"
        }
    }

    /// Le bouton « Aujourd'hui » n'apparaît que si aujourd'hui n'est pas déjà affiché.
    private var showsToday: Bool {
        let now = Date()
        switch layout {
        case .day: return selected.isSameDay(as: now)
        case .list: return true
        case .week, .threeDays:
            return visibleDays.contains { $0.isSameDay(as: now) } || Calendar.paris.isDateInWeekend(now)
        }
    }

    // MARK: - Pages

    /// Le week-end, on ouvre directement le lundi suivant.
    private static func initialDay() -> Date {
        let today = Date().startOfDay
        switch Calendar.paris.component(.weekday, from: today) {
        case 7: return today.adding(days: 2)
        case 1: return today.adding(days: 1)
        default: return today
        }
    }

    private static func page(of day: Date, in layout: PlanningLayout) -> Int {
        switch layout {
        case .day, .list: pageOf(day)
        case .week: pageOf(day) / 7
        case .threeDays: threeHome
        }
    }

    private var pageRange: Range<Int> {
        switch layout {
        case .week: weekPages
        // Borne basse : pas de jour ouvré avant l'origine.
        case .threeDays: (threeHome - threeAnchor / 3)..<(threeHome + 2000)
        case .day, .list: dayPages
        }
    }

    /// Jours affichés par une page de la disposition courante.
    private func days(ofPage page: Int) -> [Date] {
        switch layout {
        case .week:
            let monday = dayOf(page * 7)
            // Samedi et dimanche seulement s'il y a cours.
            return (0..<7)
                .filter { $0 < 5 || !app.seances(on: monday.adding(days: $0)).isEmpty }
                .map { monday.adding(days: $0) }
        case .threeDays:
            let start = threeAnchor + 3 * (page - threeHome)
            return (0..<3).map { dateOfWorkday(start + $0) }
        case .day, .list:
            return [dayOf(page)]
        }
    }

    private var visibleDays: [Date] {
        days(ofPage: page ?? Self.page(of: selected, in: layout))
    }

    private func pageChanged(_ page: Int) {
        let shown = days(ofPage: page)
        selected = shown.first(where: { $0.isSameDay(as: .now) }) ?? shown.first ?? selected
        prefetch()
    }

    /// Détail des cours affichés téléchargé d'avance : leur fiche s'ouvre complète.
    private func prefetch() {
        guard layout != .list else { return }
        let state = app, days = visibleDays
        // En série : un jour après l'autre, sans multiplier les requêtes en parallèle.
        Task {
            for day in days { await state.prefetchSeanceDetails(day) }
        }
    }

    private func jump(to day: Date) {
        selected = day
        switch layout {
        case .threeDays:
            threeAnchor = workdayOf(day)
            page = threeHome
        case .day, .week:
            page = Self.page(of: day, in: layout)
        case .list:
            break
        }
        prefetch()
    }

    private func goTo(_ day: Date) {
        if layout == .threeDays { return jump(to: day) }
        withAnimation { page = Self.page(of: day, in: layout) }
    }

    private func setLayout(_ new: PlanningLayout) {
        guard new != layout else { return }
        app.planningLayout = new.rawValue
        threeAnchor = workdayOf(selected)
        layout = new
        page = Self.page(of: selected, in: new)
        prefetch()
    }

    /// Depuis une grille : ouvre le jour touché en vue Jour.
    private func openDay(_ day: Date) {
        selected = day
        setLayout(.day)
    }

    private func show(_ seance: Seance) {
        opened = OpenedSeance(seance: seance)
    }

    /// Ouvre le jour demandé par une notification, et la séance si elle existe encore.
    private func handle(_ request: OpenRequest) {
        app.openRequest = nil
        app.reloadCache()
        jump(to: request.day.startOfDay)
        if let uid = request.uid, let seance = app.seances.first(where: { $0.uid == uid }) {
            show(seance)
        }
    }
}

// MARK: - Bandeau de la semaine (vue Jour)

private struct WeekStrip: View {
    let selected: Date
    let hasCourses: @MainActor (Date) -> Bool
    let select: @MainActor (Date) -> Void

    var body: some View {
        let monday = mondayOf(selected)
        HStack(spacing: 0) {
            Button {
                select(selected.adding(days: -7))
            } label: {
                Image(systemName: "chevron.left")
                    .frame(width: 32, height: 44)
                    .contentShape(.rect)
            }
            .accessibilityLabel("Semaine précédente")
            ForEach(0..<7, id: \.self) { i in
                let day = monday.adding(days: i)
                DayPill(day: day,
                        isSelected: day.isSameDay(as: selected),
                        isToday: day.isSameDay(as: .now),
                        hasCourses: hasCourses(day),
                        action: { select(day) })
                    .frame(maxWidth: .infinity)
            }
            Button {
                select(selected.adding(days: 7))
            } label: {
                Image(systemName: "chevron.right")
                    .frame(width: 32, height: 44)
                    .contentShape(.rect)
            }
            .accessibilityLabel("Semaine suivante")
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 4)
        .padding(.vertical, 6)
        .glassEffect(.regular, in: .rect(cornerRadius: 26))
        .padding(.horizontal)
    }
}

private struct DayPill: View {
    let day: Date
    let isSelected: Bool
    let isToday: Bool
    let hasCourses: Bool
    let action: @MainActor () -> Void

    var body: some View {
        Button {
            action()
        } label: {
            VStack(spacing: 4) {
                Text(day.fr("EEEEEE").uppercased())
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                Text(day.fr("d"))
                    .font(.body.weight(isSelected || isToday ? .bold : .regular))
                    .foregroundStyle(isSelected ? AnyShapeStyle(Color.white) : isToday ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.primary))
                    .frame(width: 36, height: 36)
                    .background {
                        if isSelected {
                            Circle().fill(.tint)
                        } else if isToday {
                            Circle().strokeBorder(.tint, lineWidth: 1.5)
                        }
                    }
                Circle()
                    .fill(.secondary)
                    .frame(width: 5, height: 5)
                    .opacity(hasCourses ? 1 : 0)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(day.fr("EEEE d MMMM"))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .animation(.snappy, value: isSelected)
    }
}
