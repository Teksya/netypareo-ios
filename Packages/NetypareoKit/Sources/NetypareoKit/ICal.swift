import Foundation

/// Lit le flux iCal NetYParéo. `codeApprenant` sert à retrouver le code séance dans l'UID
/// (format `{codeApprenant}{codeSeance}@NetYpareo`).
public func parseIcal(_ ics: String, codeApprenant: Int? = nil) -> [Seance] {
    var seances: [Seance] = []
    var event: [String: String]?
    for line in unfold(ics) {
        if line == "BEGIN:VEVENT" {
            event = [:]
        } else if line == "END:VEVENT" {
            if let event, let seance = seance(from: event, codeApprenant: codeApprenant) { seances.append(seance) }
            event = nil
        } else if event != nil, let colon = line.firstIndex(of: ":"), colon != line.startIndex {
            let key = line[..<colon].split(separator: ";", maxSplits: 1)[0]
            event?[String(key)] = String(line[line.index(after: colon)...])
        }
    }
    return seances.sorted { $0.start < $1.start }
}

/// Recolle les lignes longues (une ligne qui commence par une espace prolonge la précédente).
/// `isNewline` couvre "\r\n", qui est un seul caractère pour Swift.
private func unfold(_ ics: String) -> [String] {
    var lines: [String] = []
    for raw in ics.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline) {
        if (raw.hasPrefix(" ") || raw.hasPrefix("\t")) && !lines.isEmpty {
            lines[lines.count - 1] += raw.dropFirst()
        } else if !raw.isEmpty {
            lines.append(String(raw))
        }
    }
    return lines
}

private func seance(from e: [String: String], codeApprenant: Int?) -> Seance? {
    guard let start = icalDate(e["DTSTART"]), let end = icalDate(e["DTEND"]) else { return nil }
    let uid = e["UID"] ?? "\(e["DTSTART"] ?? "")\(e["SUMMARY"] ?? "")"
    let summary = icalText(e["SUMMARY"] ?? "")
    let dash = summary.range(of: " - ")
    return Seance(
        uid: uid,
        codeSeance: codeSeance(fromUid: uid, codeApprenant: codeApprenant),
        subject: dash.map { String(summary[..<$0.lowerBound]).trimmed } ?? summary,
        teachers: dash.map { String(summary[$0.upperBound...]).trimmed } ?? "",
        room: icalText(e["LOCATION"] ?? ""),
        group: icalText(e["DESCRIPTION"] ?? ""),
        start: start,
        end: end
    )
}

private func codeSeance(fromUid uid: String, codeApprenant: Int?) -> Int? {
    guard let codeApprenant else { return nil }
    let digits = uid.split(separator: "@", omittingEmptySubsequences: false)[0]
    let prefix = String(codeApprenant)
    guard digits.hasPrefix(prefix) else { return nil }
    return Int(digits.dropFirst(prefix.count))
}

/// Dates à l'heure de Paris, ou UTC avec le suffixe Z.
private func icalDate(_ value: String?) -> Date? {
    guard let m = value?.trimmed.firstMatch("^(\\d{4})(\\d{2})(\\d{2})(?:T(\\d{2})(\\d{2})(\\d{2})(Z)?)?$") else { return nil }
    let p = (1...6).map { Int(m[$0] ?? "0") ?? 0 }
    if m[7] == "Z" {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        return utc.date(from: DateComponents(year: p[0], month: p[1], day: p[2], hour: p[3], minute: p[4], second: p[5]))
    }
    return parisDate(p[0], p[1], p[2], p[3], p[4], p[5])
}

private func icalText(_ value: String) -> String {
    value
        .replacingOccurrences(of: "\\n", with: "\n")
        .replacingOccurrences(of: "\\N", with: "\n")
        .replacingOccurrences(of: "\\,", with: ",")
        .replacingOccurrences(of: "\\;", with: ";")
        .replacingOccurrences(of: "\\\\", with: "\\")
        .trimmed
}
