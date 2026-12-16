import SwiftUI
import NetypareoKit

/// Cahier de textes des dernières semaines : une section par jour, filtrable par matière.
struct CahierView: View {
    @Environment(AppState.self) private var app

    var body: some View {
        NavigationStack {
            CachedContent(load: { app.cahierDeTextes() }) { entries, status in
                CahierList(entries: entries, status: status)
            }
            .navigationTitle("Cahier de textes")
            .navigationDestination(for: CahierEntry.self) { CahierDetail(entry: $0) }
        }
    }
}

/// Les séances d'un même jour.
private struct DayGroup: Identifiable {
    let day: Date?
    var entries: [CahierEntry]
    var id: Date? { day }
}

private struct CahierList: View {
    let entries: [CahierEntry]
    let status: CacheStatus

    @State private var showUpcoming = false
    @State private var subject: String?
    /// Plus proches d'aujourd'hui en premier (la plus récente, ou la prochaine), sinon l'inverse.
    @State private var nearestFirst = true
    @State private var query = ""

    private var past: [CahierEntry] {
        let now = Date()
        // Sans date en dernier : on ne sait pas les placer.
        return entries.filter { ($0.date ?? .distantPast) <= now }
            .sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
    }

    /// Les formateurs saisissent parfois l'année entière à l'avance : la plus proche d'abord.
    private var upcoming: [CahierEntry] {
        let now = Date()
        return entries.filter { ($0.date ?? .distantPast) > now }
            .sorted { ($0.date ?? .distantPast) < ($1.date ?? .distantPast) }
    }

    private func matches(_ e: CahierEntry) -> Bool {
        query.isEmpty || [e.title, e.content, e.subject, e.teacher].contains { $0.localizedStandardContains(query) }
    }

    /// Les jours suivent le tri choisi, mais dans une journée on lit toujours dans l'ordre des heures.
    private func groups(_ list: [CahierEntry]) -> [DayGroup] {
        var groups: [DayGroup] = []
        for e in list {
            let day = e.date?.startOfDay
            if let i = groups.firstIndex(where: { $0.day == day }) {
                groups[i].entries.append(e)
            } else {
                groups.append(DayGroup(day: day, entries: [e]))
            }
        }
        for i in groups.indices {
            groups[i].entries.sort { ($0.date ?? .distantPast) < ($1.date ?? .distantPast) }
        }
        return groups
    }

    var body: some View {
        let pastList = past, upcomingList = upcoming
        let nearest = showUpcoming ? upcomingList : pastList
        let ordered: [CahierEntry] = nearestFirst ? nearest : nearest.reversed()
        let filtered = ordered.filter { (subject == nil || $0.subject == subject) && matches($0) }
        List {
            if status.error != nil {
                OfflineBanner(status: status)
            }
            if !entries.isEmpty {
                Picker("Période", selection: $showUpcoming) {
                    Text("Passées (\(pastList.count))").tag(false)
                    Text("À venir (\(upcomingList.count))").tag(true)
                }
                .pickerStyle(.segmented)
                .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
                .listRowBackground(Color.clear)
                SubjectChips(entries: ordered, selected: $subject)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }
            ForEach(groups(filtered)) { group in
                Section {
                    ForEach(group.entries, id: \.self) { entry in
                        NavigationLink(value: entry) { EntryRow(entry: entry) }
                    }
                } header: {
                    DayHeader(day: group.day)
                }
            }
        }
        .navigationSubtitle(entries.isEmpty ? "" : "\(entries.count) séances saisies")
        .searchable(text: $query, prompt: "Titre, contenu, formateur")
        .refreshable { await status.refresh() }
        .onChange(of: showUpcoming) { subject = nil }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Picker("Ordre", selection: $nearestFirst) {
                        Text("Plus proches d'abord").tag(true)
                        Text("Plus lointaines d'abord").tag(false)
                    }
                } label: {
                    Label("Ordre", systemImage: "arrow.up.arrow.down")
                }
            }
        }
        .overlay {
            if entries.isEmpty {
                ContentUnavailableView("Cahier vide", systemImage: "book.closed",
                                       description: Text("Aucun contenu saisi par les formateurs sur les dernières semaines."))
            } else if filtered.isEmpty && !query.isEmpty {
                ContentUnavailableView.search(text: query)
            } else if filtered.isEmpty {
                ContentUnavailableView(showUpcoming ? "Rien de prévu" : "Rien pour l'instant",
                                       systemImage: showUpcoming ? "calendar.badge.clock" : "clock.arrow.circlepath")
            }
        }
        .animation(.default, value: subject)
        .animation(.default, value: showUpcoming)
    }
}

private struct DayHeader: View {
    let day: Date?

    private var relative: String {
        guard let day else { return "" }
        let ago = Calendar.paris.dateComponents([.day], from: day, to: Date().startOfDay).day ?? 0
        return switch ago {
        case 0: "Aujourd'hui"
        case 1: "Hier"
        case -1: "Demain"
        case ..<0: "Dans \(-ago) jours"
        default: "Il y a \(ago) jours"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(day.map { $0.fr("EEEE d MMMM").capitalizedFirst } ?? "Date inconnue")
                .font(.headline)
                .foregroundStyle(.primary)
            if day != nil {
                Text(relative)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .textCase(nil)
    }
}

private struct EntryRow: View {
    let entry: CahierEntry

    /// "de 8h00 à 10h00" -> "8h00 - 10h00"
    private var hours: String {
        guard let m = entry.when.firstMatch(of: /de (\d{1,2}h\d{2}) à (\d{1,2}h\d{2})/) else { return "" }
        return "\(m.1) - \(m.2)"
    }

    /// Le contenu sur une ligne, sans puces ni répétition du titre.
    private var preview: String {
        guard entry.content != entry.title else { return "" }
        return entry.content.split(separator: "\n")
            .map { $0.replacing(/^[•\-\s]+/, with: "").trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && $0 != entry.title }
            .joined(separator: " · ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Label {
                    Text(capitalizeWords(entry.subject)).lineLimit(1)
                } icon: {
                    Circle().fill(subjectColor(entry.subject)).frame(width: 8, height: 8)
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(subjectColor(entry.subject))
                Spacer()
                if !hours.isEmpty {
                    Text(hours)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
            Text(entry.title.isEmpty ? "Sans titre" : entry.title)
                .font(.headline)
            if !preview.isEmpty {
                Text(preview)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            if !entry.resources.isEmpty {
                Label(entry.resources.count == 1 ? "1 pièce jointe" : "\(entry.resources.count) pièces jointes",
                      systemImage: "paperclip")
                    .font(.footnote)
                    .foregroundStyle(.tint)
            }
        }
        .padding(.vertical, 4)
    }
}

/// Une séance du cahier en entier.
private struct CahierDetail: View {
    let entry: CahierEntry

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    if !entry.subject.isEmpty {
                        Text(capitalizeWords(entry.subject))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(subjectColor(entry.subject))
                    }
                    Text(entry.title.isEmpty ? "Sans titre" : entry.title)
                        .font(.title3.bold())
                    let info = [entry.when, entry.teacher].filter { !$0.isEmpty }.joined(separator: " · ")
                    if !info.isEmpty {
                        Text(info)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
            }
            // Pièces jointes avant le texte, souvent long : on les trouve sans défiler.
            if !entry.resources.isEmpty {
                Section("Pièces jointes") {
                    ForEach(entry.resources, id: \.self) { AttachmentButton(link: $0) }
                }
            }
            if !entry.content.isEmpty && entry.content != entry.title {
                Section("Contenu") {
                    Text(entry.content)
                        .textSelection(.enabled)
                        .padding(.vertical, 4)
                }
            }
        }
        .navigationTitle(entry.date.map { $0.fr("EEEE d MMMM").capitalizedFirst } ?? "Séance")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Filtre par matière : pastilles en verre, les plus fréquentes d'abord.
private struct SubjectChips: View {
    let entries: [CahierEntry]
    @Binding var selected: String?

    var body: some View {
        var counts: [String: Int] = [:]
        for e in entries { counts[e.subject, default: 0] += 1 }
        let subjects = counts.keys.sorted { (counts[$0]!, $1) > (counts[$1]!, $0) }
        return ScrollView(.horizontal) {
            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 8) {
                    chip("Tout (\(entries.count))", color: nil, isOn: selected == nil) { selected = nil }
                    ForEach(subjects, id: \.self) { s in
                        chip("\(capitalizeWords(s)) (\(counts[s] ?? 0))", color: subjectColor(s), isOn: selected == s) {
                            selected = selected == s ? nil : s
                        }
                    }
                }
                .padding(.horizontal)
                .padding(.vertical, 6)
            }
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
    }

    private func chip(_ title: String, color: Color?, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let color {
                    Circle().fill(color).frame(width: 8, height: 8)
                }
                Text(title).lineLimit(1)
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(isOn ? .white : .primary)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .buttonStyle(.plain)
        .glassEffect(isOn ? .regular.tint(.accentColor).interactive() : .regular.interactive(), in: .capsule)
    }
}
