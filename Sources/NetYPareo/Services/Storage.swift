import Foundation
import Security
import NetypareoKit

/// Clés des réglages, les mêmes que dans l'app Flutter.
enum Keys {
    static let username = "username"
    static let password = "password"
    static let ical = "icalUrl"
    static let profile = "profile"
    static let seances = "seances"
    static let lastSync = "lastSync"
    static let alerts = "alerts"
    static let alertsAsked = "alertsAsked"
    static let planningLayout = "planningLayout"
    static let server = "server"
    static let demo = "demo"
}

/// Identifiants et lien iCal (secret : il donne le planning sans mot de passe) dans le trousseau.
/// Lisibles après le premier déverrouillage, pour la synchronisation en arrière-plan.
enum Keychain {
    private static func query(_ key: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "fr.babouins.netypareo",
         kSecAttrAccount as String: key]
    }

    static func get(_ key: String) -> String? {
        var q = query(key)
        q[kSecReturnData as String] = true
        var result: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func set(_ key: String, _ value: String) {
        SecItemDelete(query(key) as CFDictionary)
        var q = query(key)
        q[kSecValueData as String] = Data(value.utf8)
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(q as CFDictionary, nil)
    }

    static func deleteAll() {
        SecItemDelete([kSecClass as String: kSecClassGenericPassword,
                       kSecAttrService as String: "fr.babouins.netypareo"] as CFDictionary)
    }
}

/// Le planning enregistré, partagé entre l'app et la synchronisation en arrière-plan.
enum PlanningStore {
    static func read() -> [Seance]? {
        guard let data = UserDefaults.standard.data(forKey: Keys.seances) else { return nil }
        return try? JSONDecoder().decode([Seance].self, from: data)
    }

    static var lastSync: Date? { UserDefaults.standard.object(forKey: Keys.lastSync) as? Date }

    /// Enregistre la nouvelle version et renvoie ce qui a changé depuis la dernière enregistrée,
    /// par l'app ou par la tâche de fond.
    static func save(_ fresh: [Seance]) throws -> [SeanceChange] {
        let previous = read()
        let now = Date()
        if fresh.isEmpty && (previous ?? []).contains(where: { $0.end > now }) {
            // Un flux vide alors qu'il restait des cours : incident côté serveur, on garde l'ancien planning.
            throw NetypareoError("NetYParéo a renvoyé un planning vide.")
        }
        UserDefaults.standard.set(try JSONEncoder().encode(fresh), forKey: Keys.seances)
        UserDefaults.standard.set(now, forKey: Keys.lastSync)
        return previous.map { diffSeances($0, fresh, now: now) } ?? []
    }

    /// L'instance NetYParéo choisie à la connexion. Gardée après la déconnexion, pour la reproposer.
    static var server: NetypareoServer? {
        get {
            UserDefaults.standard.data(forKey: Keys.server).flatMap { try? JSONDecoder().decode(NetypareoServer.self, from: $0) }
        }
        set {
            UserDefaults.standard.set(newValue.flatMap { try? JSONEncoder().encode($0) }, forKey: Keys.server)
        }
    }

    static var profile: Profile? {
        get {
            UserDefaults.standard.data(forKey: Keys.profile).flatMap { try? JSONDecoder().decode(Profile.self, from: $0) }
        }
        set {
            UserDefaults.standard.set(newValue.flatMap { try? JSONEncoder().encode($0) }, forKey: Keys.profile)
        }
    }
}
