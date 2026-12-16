import Foundation

/// Un changement de l'emploi du temps entre deux synchronisations.
public struct SeanceChange: Hashable, Sendable {
    public enum Kind: Sendable { case added, removed, modified }

    public var kind: Kind
    public var before: Seance?
    public var after: Seance?

    /// La séance telle qu'elle est maintenant (ou telle qu'elle était, si elle a été retirée).
    public var seance: Seance { after ?? before! }

    public var timeChanged: Bool { before?.start != after?.start || before?.end != after?.end }
    public var roomChanged: Bool { before?.room != after?.room }
    public var teachersChanged: Bool { before?.teachers != after?.teachers }
    public var subjectChanged: Bool { before?.subject != after?.subject }
}

/// Compare deux versions du planning, séance par séance (même UID = même séance).
///
/// Seuls les cours pas encore terminés à `now` comptent : un cours passé qui disparaît du
/// flux n'intéresse personne. Le groupe n'est pas comparé, il change sans effet pour l'apprenant.
public func diffSeances(_ before: [Seance], _ after: [Seance], now: Date) -> [SeanceChange] {
    func upcoming(_ s: Seance) -> Bool { s.end > now }
    let old = Dictionary(before.filter(upcoming).map { ($0.uid, $0) }, uniquingKeysWith: { _, last in last })
    var changes: [SeanceChange] = []
    var seen: Set<String> = []
    for s in after {
        seen.insert(s.uid)
        guard let previous = old[s.uid] else {
            // Un cours déplacé du passé vers le futur n'est pas dans `old` : on le compare quand même.
            guard upcoming(s) else { continue }
            let wasPast = before.first { $0.uid == s.uid }
            changes.append(wasPast == nil
                ? SeanceChange(kind: .added, after: s)
                : SeanceChange(kind: .modified, before: wasPast, after: s))
            continue
        }
        let change = SeanceChange(kind: .modified, before: previous, after: s)
        if change.timeChanged || change.roomChanged || change.teachersChanged || change.subjectChanged {
            changes.append(change)
        }
    }
    for s in old.values where !seen.contains(s.uid) {
        changes.append(SeanceChange(kind: .removed, before: s))
    }
    return changes.sorted { $0.seance.start < $1.seance.start }
}
