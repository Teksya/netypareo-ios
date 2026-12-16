import SwiftUI
import NetypareoKit

/// Travail à faire : les devoirs rangés par jour d'échéance, les retards en haut.
struct TravailView: View {
    @Environment(AppState.self) private var app

    var body: some View {
        NavigationStack {
            CachedContent(load: { app.travailAFaire() }) { items, status in
                TravailList(all: items, status: status)
            }
            .navigationTitle("Travail à faire")
        }
    }
}

private struct TravailList: View {
    let all: [TravailAFaire]
    let status: CacheStatus

    @Environment(AppState.self) private var app
    @State private var subject: String?
    @State private var hideDone = false
    /// État « fait » affiché en attendant que le site le confirme (mise à jour optimiste).
    @State private var pending: [Int: Bool] = [:]
    @State private var busy: Set<Int> = []
    @State private var error: String?

    private func isDone(_ t: TravailAFaire) -> Bool { pending[t.code] ?? t.done }

    private var shown: [TravailAFaire] {
        all.filter { (subject == nil || $0.subject == subject) && !(hideDone && isDone($0)) }
            .sorted { a, b in
                // Tri complet : même ordre à chaque affichage.
                if a.dueDate != b.dueDate { return a.dueDate < b.dueDate }
                if a.subject != b.subject { return a.subject < b.subject }
                return a.code < b.code
            }
    }

    private var subtitle: String {
        switch all.filter({ !isDone($0) }).count {
        case 0: "Rien à faire, profites-en"
        case 1: "1 travail à faire"
        case let n: "\(n) travaux à faire"
        }
    }

    var body: some View {
        let visible = shown
        let days = Dictionary(grouping: visible) { $0.dueDate.startOfDay }
        List {
            if status.error != nil {
                OfflineBanner(status: status)
            }
            if !all.isEmpty {
                SubjectChips(all: all, selected: $subject)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }
            ForEach(days.keys.sorted(), id: \.self) { day in
                let items = days[day] ?? []
                Section {
                    ForEach(items, id: \.code) { t in row(t) }
                } header: {
                    DueHeader(day: day, late: items.contains { $0.late && !isDone($0) })
                }
            }
        }
        .navigationSubtitle(subtitle)
        .refreshable { await status.refresh() }
        .overlay {
            if visible.isEmpty {
                ContentUnavailableView("Aucun travail à faire", systemImage: "checkmark.circle",
                                       description: Text("Tire vers le bas pour vérifier à nouveau."))
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Toggle("Masquer les faits", systemImage: "eye.slash", isOn: $hideDone)
                } label: {
                    Label("Filtres", systemImage: "line.3.horizontal.decrease")
                }
            }
        }
        .onChange(of: all) { _, fresh in
            // La version à jour confirme l'état : plus besoin de l'afficher en attente.
            for t in fresh where pending[t.code] == t.done { pending[t.code] = nil }
        }
        .alert("Action impossible", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK") { error = nil }
        } message: {
            Text(error ?? "")
        }
        .animation(.default, value: hideDone)
        .animation(.default, value: subject)
    }

    private func row(_ t: TravailAFaire) -> some View {
        let done = isDone(t)
        // Annuler demande le code du « fait », connu seulement après rechargement de la page.
        let disabled = busy.contains(t.code) || (done && t.codeTravailFait == nil)
        return TravailRow(travail: t, done: done, busy: busy.contains(t.code), disabled: disabled) { toggle(t) }
            .swipeActions(edge: .leading) {
                Button { toggle(t) } label: {
                    Label(done ? "Pas fait" : "Fait", systemImage: done ? "arrow.uturn.backward" : "checkmark")
                }
                .tint(done ? .gray : .green)
                .disabled(disabled)
            }
    }

    /// Seule écriture sur le site. Affichée tout de suite, annulée avec une alerte si le site refuse.
    private func toggle(_ t: TravailAFaire) {
        let done = !isDone(t)
        pending[t.code] = done
        busy.insert(t.code)
        Task {
            do {
                if done { try await app.declarerFait(t) } else { try await app.annulerFait(t) }
                await status.refresh()
            } catch {
                pending[t.code] = nil
                self.error = AppState.message(for: error)
            }
            busy.remove(t.code)
        }
    }
}

private struct DueHeader: View {
    let day: Date
    let late: Bool

    private var inDays: Int {
        Calendar.paris.dateComponents([.day], from: Date().startOfDay, to: day).day ?? 0
    }

    private var relative: String {
        switch inDays {
        case 0: "Pour aujourd'hui"
        case 1: "Pour demain"
        case ..<0: "En retard de \(-inDays) jour\(inDays < -1 ? "s" : "")"
        default: "Dans \(inDays) jours"
        }
    }

    var body: some View {
        let urgent = late || inDays <= 1
        VStack(alignment: .leading, spacing: 2) {
            Text(day.fr("EEEE d MMMM").capitalizedFirst)
                .font(.headline)
                .foregroundStyle(.primary)
            Text(relative)
                .font(.subheadline)
                .foregroundStyle(urgent ? .red : .secondary)
        }
        .textCase(nil)
    }
}

private struct TravailRow: View {
    let travail: TravailAFaire
    let done: Bool
    let busy: Bool
    let disabled: Bool
    let onToggle: () -> Void

    private var given: String {
        [travail.givenOn.isEmpty ? "" : "Donné le \(travail.givenOn.lowercased())",
         travail.teacher.isEmpty ? "" : "par \(travail.teacher)"]
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label {
                    Text(capitalizeWords(travail.subject))
                } icon: {
                    Circle().fill(subjectColor(travail.subject)).frame(width: 8, height: 8)
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(subjectColor(travail.subject))
                Spacer()
                if done {
                    Badge(label: "Fait", color: .green)
                } else if travail.late {
                    Badge(label: "En retard", color: .red)
                }
            }
            Text(travail.content.isEmpty ? "Pas de consigne écrite." : travail.content)
                .strikethrough(done)
                .textSelection(.enabled)
            ForEach(travail.documents, id: \.self) { doc in
                AttachmentButton(link: doc)
            }
            if !given.isEmpty {
                Text(given)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            if travail.toHandIn && !done {
                Label("Travail à rendre : dépose ton fichier sur le site NetYParéo.", systemImage: "arrow.up.doc")
                    .font(.footnote)
                    .foregroundStyle(.orange)
            }
            HStack {
                Spacer()
                Button(action: onToggle) {
                    if busy {
                        ProgressView()
                    } else {
                        Label(done ? "Pas fait" : "Fait", systemImage: done ? "arrow.uturn.backward" : "checkmark")
                    }
                }
                .buttonStyle(.bordered)
                .tint(done ? .gray : .green)
                .disabled(disabled)
            }
        }
        // Plusieurs boutons dans la ligne : sans ça, un appui sur la ligne les déclenche tous.
        .buttonStyle(.borderless)
        .opacity(done ? 0.6 : 1)
        .padding(.vertical, 4)
    }
}

private struct Badge: View {
    let label: String
    let color: Color

    var body: some View {
        Text(label)
            .font(.caption.weight(.semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .overlay(Capsule().stroke(color))
    }
}

/// Filtre par matière : pastilles en verre, matières dans l'ordre d'apparition.
private struct SubjectChips: View {
    let all: [TravailAFaire]
    @Binding var selected: String?

    var body: some View {
        var counts: [String: Int] = [:]
        var subjects: [String] = []
        for t in all {
            if counts[t.subject] == nil { subjects.append(t.subject) }
            counts[t.subject, default: 0] += 1
        }
        return ScrollView(.horizontal) {
            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 8) {
                    chip("Tout (\(all.count))", color: nil, isOn: selected == nil) { selected = nil }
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
