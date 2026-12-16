import Foundation
import Testing
@testable import NetypareoKit

/// Le mode démo doit toujours montrer quelque chose, quel que soit le jour où Apple le relit.
@Suite struct DemoDataTests {
    @Test(arguments: [parisDate(2026, 12, 16, 10)!, parisDate(2027, 1, 2, 9)!, parisDate(2027, 7, 14, 15)!])
    func alwaysHasCoursesThisWeekAndData(now: Date) {
        let seances = DemoData.seances(around: now)
        let monday = DemoData.seances(around: now).filter {
            Calendar.paris.isDate($0.start, equalTo: now, toGranularity: .weekOfYear)
        }
        #expect(!monday.isEmpty)
        #expect(seances.contains { $0.start > now })
        #expect(!DemoData.cahier(now: now).isEmpty)
        #expect(DemoData.travail(now: now, done: []).count == 5)
        #expect(DemoData.alternance(now: now).count(.centre) > 0)
        #expect(DemoData.alternance(now: now).count(.entreprise) > 0)
    }

    @Test func seanceDetailMatchesItsSeance() throws {
        let now = parisDate(2026, 12, 16, 10)!
        let seance = try #require(DemoData.seances(around: now).first)
        let detail = DemoData.seanceDetail(code: seance.codeSeance!, now: now)
        #expect(detail.infos.contains { $0.value == seance.room })
    }

    @Test func doneWorkCanBeUndone() {
        let now = parisDate(2026, 12, 16, 10)!
        let done = DemoData.travail(now: now, done: [9002]).first { $0.code == 9002 }
        #expect(done?.done == true)
        #expect(done?.codeTravailFait == 9002)
    }

    @Test func foldersHaveFiles() {
        let root = DemoData.documents(folder: nil)
        for folder in root where folder.isFolder {
            #expect(!DemoData.documents(folder: folder.path).isEmpty)
        }
    }
}
