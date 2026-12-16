import Foundation
import Testing
@testable import NetypareoKit

// Données fictives, calquées sur les réponses réelles de NetYParéo (voir docs/netypareo-api.md),
// reprises des tests Dart de l'app Flutter (test/*.dart).

private let ics = "BEGIN:VCALENDAR\r\n"
    + "VERSION:2.0\r\n"
    + "BEGIN:VEVENT\r\n"
    + "UID:123456716572757@NetYpareo\r\n"
    + "DESCRIPTION:BTS SIO 1 GR1 - SE - 26-27\r\n"
    + "DTSTART;TZID=Europe/Paris:20260914T100000\r\n"
    + "DTEND;TZID=Europe/Paris:20260914T120000\r\n"
    + "LOCATION:(CITE) SALLE A\r\n"
    + "SUMMARY:ANGLAIS - Mme FORMATRICE\r\n"
    + "END:VEVENT\r\n"
    + "BEGIN:VEVENT\r\n"
    + "UID:123456716572764@NetYpareo\r\n"
    + "DTSTART;TZID=Europe/Paris:20260914T090000\r\n"
    + "DTEND;TZID=Europe/Paris:20260914T100000\r\n"
    + "LOCATION:(CITE) SALLE A\r\n"
    + "SUMMARY:ACCUEIL - Mme A - \r\n"
    + " Mme B\r\n"
    + "END:VEVENT\r\n"
    + "END:VCALENDAR\r\n"

@Test func cp1252DecodesWindowsCharacters() {
    #expect(decodeCp1252([0x80, 0x20, 0xE9, 0x9C, 0x92]) == "€ éœ’")
}

@Suite struct ICalTests {
    let seances = parseIcal(ics, codeApprenant: 1234567)

    @Test func sortsAndReadsParisDates() {
        #expect(seances.count == 2)
        #expect(seances.first?.subject == "ACCUEIL")
        #expect(seances.first?.start == parisDate(2026, 9, 14, 9))
        #expect(seances.last?.end == parisDate(2026, 9, 14, 12))
    }

    @Test func splitsSubjectAndTeachersAndUnfoldsLines() {
        #expect(seances.first?.teachers == "Mme A - Mme B")
        #expect(seances.last?.room == "(CITE) SALLE A")
        #expect(seances.last?.group == "BTS SIO 1 GR1 - SE - 26-27")
    }

    @Test func findsCodeSeanceInUid() {
        #expect(seances.last?.codeSeance == 16572757)
        #expect(parseIcal(ics).first?.codeSeance == nil)
    }
}

@Test func seanceDetail() throws {
    let detail = try parseSeanceDetail("""
        <div class="modal-title"><span>MATHEMATIQUES / ALGO de 10h00 à 12h00</span></div>
        <div class="modal-body"><div class="section"><div class="section-content">
          <div class="row"><div class="columns two">Groupe(s)</div><div class="columns four">G1<br>G2</div>
            <div class="columns two">Formateur(s)</div><div class="columns four"> M. PROF </div></div>
          <div class="row"><div class="columns two">Matériel(s)</div><div class="columns four"> - </div></div>
        </div></div>
        <div class="js-net-cahier"><div class="category-header-title"> Rappels </div>
          <div class="formated-text"><p>Puissances</p><ul><li><p>Racine carrée</p></li></ul></div>
          <a href="/netypareo/index.php/document/telecharger/abc/"> cours.pdf </a></div></div>
        """)
    #expect(detail.title == "MATHEMATIQUES / ALGO de 10h00 à 12h00")
    #expect(detail.infos == [.init(label: "Groupe(s)", value: "G1, G2"), .init(label: "Formateur(s)", value: "M. PROF")])
    #expect(detail.cahiers.count == 1)
    #expect(detail.cahiers.first?.title == "Rappels")
    #expect(detail.cahiers.first?.content == "Puissances\n• Racine carrée")
    #expect(detail.cahiers.first?.resources.map(\.name) == ["cours.pdf"])
}

@Suite struct AbsencesTests {
    let head = "<table><thead><tr><th>Du</th><th>Au</th><th>Durée</th><th>Motif</th><th>Détail</th></tr></thead>"

    @Test func none() throws {
        #expect(try parseAbsences(head + "<tbody><tr><td colspan=\"5\">Aucune absence constatée.</td></tr></tbody></table>").isEmpty)
    }

    @Test func readsARow() throws {
        let list = try parseAbsences(head
            + "<tbody><tr><td>02/10/2026</td><td>02/10/2026</td><td>4h00</td><td>Maladie</td><td>Certificat</td></tr></tbody></table>")
        #expect(list.count == 1)
        #expect(list.first?.from == "02/10/2026")
        #expect(list.first?.duration == "4h00")
        #expect(list.first?.reason == "Maladie")
    }
}

@Test func cahierDeTextes() throws {
    let entries = try parseCahierDeTextes("""
        <div class="js-matiere"><div class="category-header-title"> ANGLAIS </div>
          <div class="js-cahier"><div class="category-header-title"><div>Evaluation</div></div>
            <div class="net-cahier-info">Séance du <a data-code-seance="42"> Lundi 14 septembre 2026 de 10h00 à 12h00 </a> par Mme PROF</div>
            <div class="formated-text"><p>Oral</p></div></div></div>
        """)
    #expect(entries.count == 1)
    let entry = try #require(entries.first)
    #expect(entry.subject == "ANGLAIS")
    #expect(entry.title == "Evaluation")
    #expect(entry.when == "Lundi 14 septembre 2026 de 10h00 à 12h00")
    #expect(entry.teacher == "Mme PROF")
    #expect(entry.codeSeance == 42)
    #expect(entry.content == "Oral")
}

@Test func accueilAndIcalUrl() throws {
    let accueil = try parseAccueil("""
        <span class="user-info-label"> NOM Prénom <br><span>Période 2026-2027</span></span>
        <a href="/netypareo/index.php/apprenant/bulletin/1234567/">Bulletin</a>
        """)
    #expect(accueil.name == "NOM Prénom")
    #expect(accueil.period == "Période 2026-2027")
    #expect(accueil.codeApprenant == 1234567)
    #expect(parseIcalUrl("<p>https://example.org/netypareo/index.php/planning/ical/AAAA-1111/</p>")
        == "https://example.org/netypareo/index.php/planning/ical/AAAA-1111/")
}

@Test func shortSubjects() {
    #expect(shortSubject("CULTURE ECONOMIQUE JURIDIQUE ET MANAGERIALE") == "CEJM")
    #expect(shortSubject("CULTURE GENERALE ET EXPRESSION") == "CGE")
    #expect(shortSubject("MATHEMATIQUES / ALGO") == "Maths / ALGO")
    #expect(shortSubject("ANGLAIS") == "Anglais")
    #expect(shortSubject("SLAM") == "SLAM")
}
