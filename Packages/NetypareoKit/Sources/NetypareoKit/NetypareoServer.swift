import Foundation

/// L'instance NetYParéo d'un CFA, saisie par l'utilisateur à la connexion.
public struct NetypareoServer: Codable, Hashable, Sendable {
    /// "https://netypareo.mon-cfa.fr"
    public var origin: String
    /// "/netypareo/index.php" : toutes les pages du portail sont sous ce chemin.
    public var basePath: String

    /// Accepte ce qu'on copie depuis la barre d'adresse : "netypareo.mon-cfa.fr",
    /// "https://netypareo.mon-cfa.fr/netypareo/", ".../netypareo/index.php/apprenant/accueil"...
    /// Sans chemin, le portail est supposé sous /netypareo/, comme sur les instances connues.
    public init?(_ input: String) {
        var text = input.trimmed
        guard !text.isEmpty else { return nil }
        if !text.contains("://") { text = "https://" + text }
        guard let parts = URLComponents(string: text), let scheme = parts.scheme?.lowercased(),
              scheme == "https" || scheme == "http", let host = parts.host?.lowercased(), host.contains(".")
        else { return nil }
        origin = "\(scheme)://\(host)" + (parts.port.map { ":\($0)" } ?? "")
        if let indexPhp = parts.path.range(of: "index.php") {
            basePath = String(parts.path[..<indexPhp.upperBound])
        } else {
            let folder = parts.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            basePath = "/\(folder.isEmpty ? "netypareo" : folder)/index.php"
        }
    }

    /// Nom à afficher : l'hôte seul.
    public var displayName: String { URL(string: origin)?.host ?? origin }

    /// Adresse complète d'un chemin : absolu, relatif à l'hôte (il commence alors par le chemin de base,
    /// comme les liens de téléchargement et les redirections), ou relatif au portail ("/apprenant/accueil").
    public func url(_ path: String) -> URL? {
        if path.hasPrefix("http://") || path.hasPrefix("https://") { return URL(string: path) }
        if path.hasPrefix(basePath) { return URL(string: origin + path) }
        return URL(string: origin + basePath + path)
    }
}
