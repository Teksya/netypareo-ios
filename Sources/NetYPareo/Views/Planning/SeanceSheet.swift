import SwiftUI
import NetypareoKit

/// Fiche d'un cours : horaires, groupes, formateur, salle, puis le cahier de textes de la séance.
struct SeanceSheet: View {
    let seance: Seance
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header
                    // Les infos du planning d'abord : lisibles tout de suite, même hors ligne sans détail enregistré.
                    InfoCard(rows: basicRows)
                    if let code = seance.codeSeance {
                        CachedContent(load: { app.seanceDetail(code) }) { detail, status in
                            DetailSection(detail: detail, status: status)
                        }
                    }
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Fermer", systemImage: "xmark") { dismiss() }
                }
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                Image(systemName: "book.closed.fill")
                    .font(.title3)
                    .foregroundStyle(.white)
                    .frame(width: 48, height: 48)
                    .background(subjectColor(seance.subject), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                Text(capitalizeWords(seance.subject))
                    .font(.title2.bold())
            }
            VStack(alignment: .leading, spacing: 6) {
                Label("\(seance.start.hm) – \(seance.end.hm) · \(durationText(seance.duration))", systemImage: "clock")
                Label(seance.start.fr("EEEE d MMMM").capitalizedFirst, systemImage: "calendar")
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
    }

    private var basicRows: [InfoRow] {
        [
            InfoRow(label: "Groupe(s)", value: seance.group),
            InfoRow(label: "Formateur(s)", value: seance.teachers),
            InfoRow(label: "Salle(s)", value: seance.room),
        ].filter { !$0.value.isEmpty }
    }
}

private struct InfoRow {
    let label: String
    let value: String
}

/// Groupe, formateur et salle viennent déjà du planning : le détail n'ajoute que le reste.
private func isBasic(_ label: String) -> Bool {
    ["Groupe", "Formateur", "Salle"].contains { label.hasPrefix($0) }
}

private func symbol(forInfo label: String) -> String {
    if label.hasPrefix("Groupe") { return "person.3" }
    if label.hasPrefix("Formateur") { return "person" }
    if label.hasPrefix("Salle") { return "mappin.and.ellipse" }
    if label.hasPrefix("Matériel") { return "wrench.and.screwdriver" }
    if label.hasPrefix("Visio") { return "video" }
    if label.hasPrefix("Commentaire") { return "text.bubble" }
    return "info.circle"
}

private struct InfoCard: View {
    let rows: [InfoRow]

    var body: some View {
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(rows.indices, id: \.self) { i in
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(rows[i].label)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text(rows[i].value)
                                .textSelection(.enabled)
                        }
                    } icon: {
                        Image(systemName: symbol(forInfo: rows[i].label))
                            .foregroundStyle(.tint)
                    }
                }
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
    }
}

private struct DetailSection: View {
    let detail: SeanceDetail
    let status: CacheStatus

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            InfoCard(rows: detail.infos.filter { !isBasic($0.label) }.map { InfoRow(label: $0.label, value: $0.value) })
            Text("Cahier de textes")
                .font(.title3.bold())
            if detail.cahiers.isEmpty {
                Text("Rien de saisi pour cette séance.")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(detail.cahiers.indices, id: \.self) { i in
                    CahierEntryCard(entry: detail.cahiers[i])
                }
            }
            OfflineBanner(status: status)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct CahierEntryCard: View {
    let entry: CahierEntry

    var body: some View {
        let meta = [entry.when, entry.teacher].filter { !$0.isEmpty }.joined(separator: " · ")
        VStack(alignment: .leading, spacing: 10) {
            if !entry.title.isEmpty {
                Text(entry.title).font(.headline)
            }
            if !meta.isEmpty {
                Text(meta).font(.footnote).foregroundStyle(.secondary)
            }
            // Pièces jointes avant le texte, souvent long : on les trouve sans défiler.
            if !entry.resources.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(entry.resources, id: \.self) { link in
                        AttachmentButton(link: link)
                    }
                }
            }
            if !entry.content.isEmpty && entry.content != entry.title {
                Text(entry.content)
                    .textSelection(.enabled)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}
