import SwiftUI
import NetypareoKit

/// Documents de liaison : échanges entre le CFA, l'entreprise et l'apprenant.
struct LiaisonView: View {
    @Environment(AppState.self) private var app

    var body: some View {
        CachedContent(load: { app.docsLiaison() }) { docs, status in
            LiaisonList(docs: docs, status: status)
        }
        .navigationTitle("Documents de liaison")
    }
}

/// Encore à retourner sur le site.
private func isPending(_ doc: DocLiaison) -> Bool { doc.toReturn && !doc.returned }

private struct LiaisonList: View {
    let docs: [DocLiaison]
    let status: CacheStatus

    var body: some View {
        List {
            if status.error != nil {
                OfflineBanner(status: status)
            }
            ForEach(docs, id: \.code) { doc in
                NavigationLink {
                    LiaisonDetailView(doc: doc)
                } label: {
                    LiaisonRow(doc: doc)
                }
            }
        }
        .overlay {
            if docs.isEmpty {
                ContentUnavailableView("Aucun document de liaison", systemImage: "arrow.left.arrow.right",
                                       description: Text("Rien reçu du CFA ou de ton entreprise sur les 12 derniers mois."))
            }
        }
        .navigationSubtitle(subtitle)
        .refreshable { await refresh() }
    }

    private func refresh() async {
        await status.refresh()
    }

    private var subtitle: String {
        let pending = docs.filter(isPending).count
        return pending == 0 ? "" : "\(pending) à retourner"
    }
}

private struct LiaisonRow: View {
    let doc: DocLiaison

    var body: some View {
        let pending = isPending(doc)
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(doc.name.isEmpty ? "Document" : doc.name)
                    .fontWeight(doc.read ? .regular : .semibold)
                let origin = [doc.sender, doc.created?.fr("d MMM yyyy") ?? ""].filter { !$0.isEmpty }
                if !origin.isEmpty {
                    Text(origin.joined(separator: " · "))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                if pending {
                    Text(doc.due.map { "À retourner avant le \($0.fr("d MMM yyyy"))" } ?? "À retourner")
                        .font(.footnote)
                        .foregroundStyle(.red)
                } else if doc.returned {
                    Text("Retourné")
                        .font(.footnote)
                        .foregroundStyle(.green)
                }
            }
        } icon: {
            Image(systemName: pending ? "arrow.uturn.backward.circle.fill" : doc.read ? "envelope.open" : "envelope.fill")
                .foregroundStyle(pending ? Color.red : Color.accentColor)
        }
    }
}

private struct LiaisonDetailView: View {
    let doc: DocLiaison
    @Environment(AppState.self) private var app

    var body: some View {
        CachedContent(load: { app.docLiaisonDetail(doc.code) }) { detail, status in
            List {
                if status.error != nil {
                    OfflineBanner(status: status)
                }
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(doc.name.isEmpty ? "Document" : doc.name)
                            .font(.title3.bold())
                        if !doc.sender.isEmpty {
                            Text("De \(doc.sender)")
                                .foregroundStyle(.secondary)
                        }
                    }
                    if !detail.text.isEmpty {
                        Text(detail.text)
                            .textSelection(.enabled)
                    }
                } footer: {
                    if isPending(doc) {
                        Text("Ce document est à retourner : fais-le depuis le site NetYParéo.")
                    }
                }
                if !detail.documents.isEmpty {
                    Section("Pièces jointes") {
                        ForEach(detail.documents, id: \.self) { link in
                            AttachmentButton(link: link)
                        }
                    }
                }
            }
        }
        .navigationTitle("Document")
        .navigationBarTitleDisplayMode(.inline)
    }
}
