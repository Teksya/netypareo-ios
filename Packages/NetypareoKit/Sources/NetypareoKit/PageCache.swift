import Foundation

/// Pages NetYParéo déjà téléchargées, gardées sur le téléphone.
///
/// On garde le texte brut de la page, pas le résultat de la lecture : les parseurs le relisent,
/// ce qui évite de sérialiser chaque modèle. Les fichiers restent dans le dossier privé de
/// l'application et sont effacés à la déconnexion (ils contiennent des données personnelles).
public actor PageCache {
    private let dir: URL

    /// Au-delà, les pages les moins récemment écrites sont supprimées (surtout des détails de séance).
    private let maxFiles = 300

    public init(directory: URL) {
        dir = directory
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    private func file(_ key: String) -> URL {
        dir.appendingPathComponent(key.replacingMatches("[^A-Za-z0-9_-]", with: "_") + ".txt")
    }

    public func read(_ key: String) -> String? {
        try? String(contentsOf: file(key), encoding: .utf8)
    }

    public func write(_ key: String, _ text: String) {
        try? text.write(to: file(key), atomically: true, encoding: .utf8)
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey]),
              files.count > maxFiles
        else { return }
        func modified(_ url: URL) -> Date {
            (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
        }
        for old in files.sorted(by: { modified($0) < modified($1) }).prefix(files.count - maxFiles) {
            try? fm.removeItem(at: old)
        }
    }

    public func clear() {
        try? FileManager.default.removeItem(at: dir)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }
}
