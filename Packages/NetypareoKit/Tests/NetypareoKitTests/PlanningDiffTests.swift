import Foundation
import Testing
@testable import NetypareoKit

private func seance(_ uid: String, _ start: Date, room: String = "SALLE A", teachers: String = "M. DUPONT") -> Seance {
    Seance(uid: uid, codeSeance: nil, subject: "MATHEMATIQUES", teachers: teachers, room: room,
           group: "BTS SIO 1", start: start, end: start.addingTimeInterval(2 * 3600))
}

@Suite struct PlanningDiffTests {
    let now = parisDate(2026, 9, 23, 12)!
    let past = seance("passe", parisDate(2026, 9, 22, 8)!)
    let lundi = seance("lundi", parisDate(2026, 9, 28, 8)!)
    let mardi = seance("mardi", parisDate(2026, 9, 29, 8)!)

    @Test func nothingChanges() {
        #expect(diffSeances([past, lundi], [past, lundi], now: now).isEmpty)
    }

    @Test func addedAndRemoved() {
        let changes = diffSeances([past, lundi], [mardi], now: now)
        #expect(changes.map(\.kind) == [.removed, .added])
        #expect(changes.map(\.seance.uid) == ["lundi", "mardi"])
    }

    @Test func pastSeanceDisappearingIsIgnored() {
        #expect(diffSeances([past, lundi], [lundi], now: now).isEmpty)
    }

    @Test func roomAndTimeChange() throws {
        let moved = seance("lundi", parisDate(2026, 9, 28, 10)!, room: "SALLE B")
        let changes = diffSeances([lundi], [moved], now: now)
        let change = try #require(changes.first)
        #expect(changes.count == 1)
        #expect(change.kind == .modified)
        #expect(change.timeChanged)
        #expect(change.roomChanged)
        #expect(!change.teachersChanged)
    }

    @Test func pastSeanceMovedToFutureIsAModification() {
        let moved = seance("passe", parisDate(2026, 9, 30, 8)!)
        #expect(diffSeances([past], [moved], now: now).map(\.kind) == [.modified])
    }
}
