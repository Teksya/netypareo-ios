import SwiftUI
import NetypareoKit

/// Relevé de notes : une section par matière, avec sa moyenne et celle du groupe.
/// La période (semestre ou année scolaire) se choisit en haut ; l'année est affichée d'abord.
struct NotesView: View {
    @Environment(AppState.self) private var app
    @State private var period = -1
    @State private var periods: [GradePeriod] = []

    var body: some View {
        CachedContent(load: { app.notes(period: period) }) { subjects, status in
            List {
                if status.error != nil {
                    OfflineBanner(status: status)
                }
                ForEach(Array(subjects.enumerated()), id: \.offset) { _, subject in
                    Section {
                        if !subject.average.isEmpty {
                            AveragesRow(subject: subject)
                        }
                        ForEach(Array(subject.grades.enumerated()), id: \.offset) { _, grade in
                            GradeRow(grade: grade)
                        }
                    } header: {
                        Text(subject.name)
                    }
                }
            }
            .refreshable { await status.refresh() }
            .overlay {
                if subjects.isEmpty {
                    ContentUnavailableView("Aucune note", systemImage: "rosette",
                                           description: Text("Aucun devoir n'a encore été saisi pour cette période."))
                }
            }
        }
        // Recharge le relevé quand la période change.
        .id(period)
        .safeAreaInset(edge: .top, spacing: 0) {
            if periods.count > 1 {
                Picker("Période", selection: $period) {
                    ForEach(periods, id: \.code) { item in
                        Text(item.code == -1 ? "Année" : item.name).tag(item.code)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .padding(.vertical, 8)
            }
        }
        .navigationTitle("Notes")
        .task {
            // Sans les périodes (hors ligne, page changée), l'écran reste sur l'année scolaire.
            do {
                for try await value in app.gradePeriods() { periods = value }
            } catch {}
        }
    }
}

private struct AveragesRow: View {
    let subject: GradeSubject

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Ma moyenne").font(.subheadline.weight(.semibold))
                Text("Groupe \(subject.groupAverage) · min \(subject.minAverage) · max \(subject.maxAverage)")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text(subject.average)
                .font(.title2.bold())
                .foregroundStyle(.tint)
                .monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }
}

private struct GradeRow: View {
    let grade: Grade

    /// « 14,50/20 » est une note ; tout autre texte (absence, dispense) est un motif.
    private var isMark: Bool { grade.value.contains("/") }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(grade.theme.isEmpty ? grade.type : grade.theme)
                    .font(.body)
                Text(details)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text(grade.value.isEmpty ? "Pas encore noté" : grade.value)
                .font(isMark ? .headline : .footnote)
                .foregroundStyle(isMark ? .primary : .secondary)
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    private var details: String {
        var parts: [String] = []
        if let date = grade.date { parts.append(date.fr("d MMM yyyy")) }
        if !grade.theme.isEmpty && !grade.type.isEmpty { parts.append(grade.type) }
        if !grade.coefficient.isEmpty { parts.append("coef. \(grade.coefficient)") }
        if !grade.teacher.isEmpty { parts.append(grade.teacher) }
        return parts.joined(separator: " · ")
    }
}
