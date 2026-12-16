import Foundation

/// Liste JSON des documents de liaison (`/pedagogie/documents-liaison/lister-ressource/ajax/`).
public func parseDocsLiaison(_ json: String) throws -> [DocLiaison] {
    guard let list = try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [Any] else { return [] }
    return list.compactMap { $0 as? [String: Any] }.map { raw in
        DocLiaison(
            code: intValue(raw["codeNetDocLiaisonDepot"]) ?? 0,
            name: ((raw["nomDepot"] as? String) ?? "").trimmed,
            created: jsonDate(raw["dateCreation"]),
            sender: personne(raw["emetteur"]),
            toReturn: (raw["isARetourner"] as? Bool) == true,
            read: isPresent(raw["dateLu"]),
            returned: isPresent(raw["dateRetour"]),
            due: jsonDate(raw["dateEcheance"])
        )
    }.sorted { ($0.created ?? .distantPast) > ($1.created ?? .distantPast) }
}

/// JSON `null` arrive en `NSNull`, pas en nil.
private func isPresent(_ value: Any?) -> Bool { value != nil && !(value is NSNull) }

// Sous Linux, JSONSerialization donne des Int ou des Double ; sur iPhone, des NSNumber qui se convertissent pareil.
private func intValue(_ value: Any?) -> Int? {
    if let i = value as? Int { return i }
    if let d = value as? Double { return Int(d) }
    return nil
}

private func personne(_ value: Any?) -> String {
    guard let p = value as? [String: Any] else { return "" }
    return ["abregeCivilite", "nom", "prenom"].compactMap { p[$0] as? String }.filter { !$0.isEmpty }.joined(separator: " ")
}

/// Dates du JSON NetYParéo : chaîne ISO ou "JJ/MM/AAAA", objet PHP `{date: ...}`, ou timestamp.
/// Les heures sans fuseau sont à l'heure de Paris.
private func jsonDate(_ value: Any?) -> Date? {
    if let d = (value as? Double) ?? (value as? Int).map(Double.init) {
        return Date(timeIntervalSince1970: d > 1e11 ? d / 1000 : d)
    }
    if let object = value as? [String: Any] { return jsonDate(object["date"]) }
    guard let text = value as? String else { return nil }
    if let fr = text.firstMatch("^(\\d{2})/(\\d{2})/(\\d{4})") {
        return parisDate(Int(fr[3]!)!, Int(fr[2]!)!, Int(fr[1]!)!)
    }
    guard let iso = text.firstMatch("^(\\d{4})-(\\d{2})-(\\d{2})(?:[ T](\\d{2}):(\\d{2})(?::(\\d{2}))?)?") else { return nil }
    let p = (1...6).map { Int(iso[$0] ?? "0") ?? 0 }
    return parisDate(p[0], p[1], p[2], p[3], p[4], p[5])
}
