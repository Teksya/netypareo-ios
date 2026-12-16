import QuickLook
import SwiftUI
import NetypareoKit

/// État d'un chargement avec cache, donné au contenu de `CachedContent`.
/// Sendable : `.refreshable { await status.refresh() }` le capture dans une closure @Sendable.
struct CacheStatus: Sendable {
    /// Une version à jour est en cours de téléchargement.
    var refreshing: Bool
    /// Le dernier téléchargement a échoué : les données affichées sont la version enregistrée.
    var error: String?
    /// Relance le téléchargement ; se termine quand la version à jour est arrivée (ou a échoué).
    var refresh: @MainActor @Sendable () async -> Void
}

/// Affiche tout de suite la version enregistrée, puis la remplace par la version à jour dès
/// qu'elle arrive. Le chargement plein écran n'apparaît que si rien n'est enregistré.
/// Pour recharger avec d'autres paramètres (un autre dossier), changer l'`.id()` de la vue.
struct CachedContent<T: Sendable, Content: View>: View {
    let load: () -> AsyncThrowingStream<T, Error>
    @ViewBuilder let content: (T, CacheStatus) -> Content

    @State private var data: T?
    @State private var refreshing = false
    @State private var error: String?

    var body: some View {
        Group {
            if let data {
                content(data, CacheStatus(refreshing: refreshing, error: error, refresh: { await run() }))
            } else if let error {
                ContentUnavailableView {
                    Label("Chargement impossible", systemImage: "icloud.slash")
                } description: {
                    Text(error)
                } actions: {
                    Button("Réessayer") { Task { await run() } }
                        .buttonStyle(.glassProminent)
                }
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .task { await run() }
    }

    private func run() async {
        refreshing = true
        error = nil
        do {
            for try await value in load() { data = value }
        } catch is CancellationError {
        } catch {
            self.error = AppState.message(for: error)
        }
        refreshing = false
    }
}

/// Bandeau « hors ligne », en tête de liste. La mise à jour en arrière-plan reste discrète.
struct OfflineBanner: View {
    let status: CacheStatus

    var body: some View {
        if status.error != nil {
            Label("Hors ligne : dernière version enregistrée.", systemImage: "icloud.slash")
                .font(.footnote)
                .foregroundStyle(.red)
        }
    }
}

/// Bouton d'une pièce jointe : la télécharge puis l'ouvre avec Quick Look.
struct AttachmentButton: View {
    let link: DocumentLink
    @Environment(AppState.self) private var app
    @State private var downloading = false
    @State private var file: URL?
    @State private var error: String?

    var body: some View {
        Button {
            Task { await open() }
        } label: {
            HStack {
                Label(link.name.isEmpty ? "Pièce jointe" : link.name, systemImage: icon(for: link.name))
                    .lineLimit(1)
                Spacer()
                if downloading { ProgressView() }
            }
        }
        .disabled(downloading)
        .quickLookPreview($file)
        .alert("Pièce jointe", isPresented: .constant(error != nil)) {
            Button("OK") { error = nil }
        } message: {
            Text(error ?? "")
        }
    }

    private func open() async {
        downloading = true
        defer { downloading = false }
        do {
            file = try await app.download(link)
        } catch {
            self.error = AppState.message(for: error)
        }
    }
}

/// Symbole SF d'après l'extension d'un fichier.
func icon(for fileName: String) -> String {
    switch fileName.split(separator: ".").last?.lowercased() {
    case "pdf": "doc.richtext"
    case "png", "jpg", "jpeg", "gif", "heic": "photo"
    case "doc", "docx", "odt", "txt": "doc.text"
    case "xls", "xlsx", "ods", "csv": "tablecells"
    case "ppt", "pptx", "odp": "rectangle.on.rectangle"
    case "zip": "doc.zipper"
    default: "paperclip"
    }
}

/// Couleur stable d'une matière, pour la reconnaître d'un écran à l'autre.
func subjectColor(_ subject: String) -> Color {
    let palette: [Color] = [.indigo, .teal, .orange, .pink, .green, .purple, .blue, .mint, .red, .brown, .cyan, .yellow]
    let hash = subject.unicodeScalars.reduce(UInt32(5381)) { ($0 &* 33) &+ $1.value }
    return palette[Int(hash % UInt32(palette.count))]
}
