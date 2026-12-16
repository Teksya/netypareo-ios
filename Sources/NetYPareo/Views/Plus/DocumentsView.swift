import SwiftUI
import NetypareoKit

/// Un dossier de l'espace Documents ; `folder` nil pour la racine. Chaque sous-dossier
/// ouvre une nouvelle instance de cet écran.
struct DocumentsView: View {
    var folder: DocEntry? = nil
    @Environment(AppState.self) private var app

    var body: some View {
        CachedContent(load: { app.documents(folder) }) { items, status in
            DocumentsList(items: items, status: status)
        }
        .navigationTitle(folder?.name ?? "Documents")
    }
}

private struct DocumentsList: View {
    let items: [DocEntry]
    let status: CacheStatus

    var body: some View {
        List {
            if status.error != nil {
                OfflineBanner(status: status)
            }
            ForEach(items, id: \.self) { entry in
                if entry.isFolder {
                    NavigationLink {
                        DocumentsView(folder: entry)
                    } label: {
                        folderLabel(entry)
                    }
                } else {
                    fileRow(entry)
                }
            }
        }
        .overlay {
            if items.isEmpty {
                ContentUnavailableView("Dossier vide", systemImage: "folder",
                                       description: Text("Aucun document déposé ici pour le moment."))
            }
        }
        .navigationSubtitle(summary)
        .refreshable { await refresh() }
    }

    private func refresh() async {
        await status.refresh()
    }

    /// "2 dossiers · 3 fichiers"
    private var summary: String {
        let files = items.filter { !$0.isFolder }.count
        let folders = items.count - files
        var parts: [String] = []
        if folders > 0 { parts.append("\(folders) dossier\(folders > 1 ? "s" : "")") }
        if files > 0 { parts.append("\(files) fichier\(files > 1 ? "s" : "")") }
        return parts.joined(separator: " · ")
    }

    private func folderLabel(_ entry: DocEntry) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.name)
                if let count = entry.count {
                    Text(count == 0 ? "Vide" : "\(count) fichier\(count > 1 ? "s" : "")")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        } icon: {
            Image(systemName: "folder.fill")
        }
    }

    @ViewBuilder
    private func fileRow(_ entry: DocEntry) -> some View {
        let details = [entry.type, entry.modified].filter { !$0.isEmpty }.joined(separator: " · ")
        VStack(alignment: .leading, spacing: 2) {
            if let link = entry.download {
                AttachmentButton(link: link)
            } else {
                // Pas de lien de téléchargement : on montre le fichier sans pouvoir l'ouvrir.
                Label(entry.name, systemImage: icon(for: entry.name))
                    .foregroundStyle(.secondary)
            }
            if !details.isEmpty {
                Text(details)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
