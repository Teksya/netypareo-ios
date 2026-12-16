import Foundation

public extension Calendar {
    /// Les CFA qui utilisent NetYParéo sont en métropole : ses dates sans fuseau sont à l'heure de Paris,
    /// quel que soit le fuseau du téléphone (ou de la machine qui lance les tests).
    static let paris: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Paris")!
        calendar.locale = Locale(identifier: "fr_FR")
        return calendar
    }()
}

/// Date à l'heure de Paris.
public func parisDate(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0, _ second: Int = 0) -> Date? {
    Calendar.paris.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute, second: second))
}

/// Décodeur Windows-1252 : NetYParéo renvoie ses pages HTML dans cet encodage.
///
/// Identique à latin1, sauf la plage 0x80-0x9F (€, apostrophes typographiques, œ...).
/// Écrit à la main plutôt que `String.Encoding.windowsCP1252` : même résultat sous Linux et sur iPhone.
public func decodeCp1252(_ bytes: some Sequence<UInt8>) -> String {
    var scalars = String.UnicodeScalarView()
    for byte in bytes {
        let value = (0x80...0x9F).contains(byte) ? cp1252High[Int(byte) - 0x80] : UInt32(byte)
        scalars.append(Unicode.Scalar(value)!)
    }
    return String(scalars)
}

private let cp1252High: [UInt32] = [
    0x20AC, 0x81, 0x201A, 0x0192, 0x201E, 0x2026, 0x2020, 0x2021,
    0x02C6, 0x2030, 0x0160, 0x2039, 0x0152, 0x8D, 0x017D, 0x8F,
    0x90, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014,
    0x02DC, 0x2122, 0x0161, 0x203A, 0x0153, 0x9D, 0x017E, 0x0178,
]

extension String {
    /// Groupes de la première correspondance (0 = tout), nil s'il n'y en a pas.
    func firstMatch(_ pattern: String, options: NSRegularExpression.Options = []) -> [String?]? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: options),
              let match = regex.firstMatch(in: self, range: NSRange(startIndex..., in: self))
        else { return nil }
        return (0..<match.numberOfRanges).map { i in
            Range(match.range(at: i), in: self).map { String(self[$0]) }
        }
    }

    func replacingMatches(_ pattern: String, with template: String, options: NSRegularExpression.Options = []) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: options) else { return self }
        return regex.stringByReplacingMatches(in: self, range: NSRange(startIndex..., in: self), withTemplate: template)
    }

    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

/// Espaces multiples réduits à un seul, bords retirés.
public func cleanText(_ text: String?) -> String {
    (text ?? "").replacingMatches("\\s+", with: " ").trimmed
}

// MARK: - Affichage

private let smallWords: Set<String> = ["ET", "DE", "DU", "DES", "LA", "LE", "LES", "EN", "A", "AU", "AUX"]

/// "CULTURE ECONOMIQUE ET JURIDIQUE" -> "Culture Economique et Juridique".
/// Les sigles courts (SISR, SLAM, ALGO) restent en majuscules.
public func capitalizeWords(_ text: String) -> String {
    text.components(separatedBy: " ").enumerated().map { (i, word) -> String in
        if word.uppercased() != word { return word }
        if i > 0 && smallWords.contains(word) { return word.lowercased() }
        if word.count <= 4 { return word }
        return String(word.prefix(1)) + word.dropFirst().lowercased()
    }.joined(separator: " ")
}

/// Matière abrégée pour les colonnes étroites : "CULTURE ECONOMIQUE JURIDIQUE ET MANAGERIALE" -> "CEJM".
/// Les noms courts restent entiers.
public func shortSubject(_ subject: String) -> String {
    let full = capitalizeWords(subject.replacingMatches("MATH[EÉ]MATIQUES", with: "Maths", options: .caseInsensitive))
    if full.count <= 12 { return full }
    let words = subject.split(whereSeparator: \.isWhitespace).map(String.init).filter {
        $0.firstMatch("[A-Za-zÀ-ÿ]") != nil && !smallWords.contains($0.uppercased())
    }
    if words.count < 2 { return full }
    return words.map { $0.prefix(1).uppercased() }.joined()
}
