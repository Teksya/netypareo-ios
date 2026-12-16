import SwiftUI
import NetypareoKit

/// Absences de l'année en cours, telles que le site les liste.
struct AbsencesView: View {
    @Environment(AppState.self) private var app

    var body: some View {
        NavigationStack {
            CachedContent(load: { app.absences() }) { absences, status in
                List {
                    if status.error != nil {
                        OfflineBanner(status: status)
                    }
                    ForEach(Array(absences.enumerated()), id: \.offset) { _, absence in
                        AbsenceRow(absence: absence)
                    }
                }
                .refreshable { await status.refresh() }
                .overlay {
                    if absences.isEmpty {
                        ContentUnavailableView("Aucune absence", systemImage: "checkmark.seal",
                                               description: Text("Rien à signaler sur l'année en cours."))
                    }
                }
            }
            .navigationTitle("Absences")
        }
    }
}

private struct AbsenceRow: View {
    let absence: Absence

    /// Le site écrit le motif ; sans motif, ou « non justifiée », l'absence reste à justifier.
    private var justified: Bool {
        !absence.reason.isEmpty && !absence.reason.lowercased().contains("non justifi")
    }

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: justified ? "checkmark" : "exclamationmark")
                .font(.body.weight(.bold))
                .foregroundStyle(justified ? Color.green : Color.red)
                .frame(width: 40, height: 40)
                .background((justified ? Color.green : Color.red).opacity(0.15), in: .circle)
            VStack(alignment: .leading, spacing: 2) {
                Text(absence.from == absence.to ? absence.from : "\(absence.from) au \(absence.to)")
                    .font(.headline)
                if !absence.reason.isEmpty {
                    Text(absence.reason)
                        .font(.subheadline)
                }
                if !absence.detail.isEmpty {
                    Text(absence.detail)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            if !absence.duration.isEmpty {
                Text(absence.duration)
                    .font(.headline)
                    .foregroundStyle(.tint)
                    .monospacedDigit()
            }
        }
        .padding(.vertical, 4)
    }
}
