import Foundation
import Testing
@testable import NetypareoKit

// Travail à faire, documents, documents de liaison et calendrier d'alternance (données fictives).

private let travailPage = """
<div class="newsfeed-by-day">
  <h1>Aujourd'hui</h1>
  <div class="newsfeed-group">
    <div class="newsfeed-group-title js-jour-taf">Semaine 39<br><span>jeudi 24/09/2026</span></div>
    <div class="newsfeed-group-items"><div class="newsfeed-item">Aucun travail à faire pour aujourd'hui</div></div>
  </div>
  <h1>A venir</h1>
  <div class="newsfeed-group">
    <div class="newsfeed-group-title js-jour-taf">Semaine 42<br><span>vendredi 16/10/2026</span></div>
    <div class="newsfeed-group-items">
      <div class="newsfeed-item js-taf-apprenant" data-code-taf="111" data-code-matiere="222">
        <div class="newsfeed-item-header flex-row"><div> ANGLAIS </div><div></div></div>
        <div class="newsfeed-item-body">
          Donné pendant le cours du <a href="javascript:void(0);" data-code-seance="333"> Jeudi 24 septembre 2026 </a>
          par <b>Mme EXEMPLE Jeanne</b>
          <div class="margin-top-1lh">
            <p>Vocabulary exercise</p>
            <div class="section"><div class="section-title">Documents</div>
              <div class="section-content"><a href="/netypareo/index.php/document/telecharger/abc/">Exercice.pdf</a></div>
            </div>
            <div><div class="text-right"><button class="js-btn-faire-taf" data-code-taf="111">Déclarer comme fait</button></div></div>
          </div>
        </div>
      </div>
      <div class="newsfeed-item js-taf-apprenant" data-code-taf="112" data-code-matiere="223">
        <div class="newsfeed-item-header flex-row"><div>MATHEMATIQUES</div></div>
        <div class="newsfeed-item-body">
          <div class="margin-top-1lh"><p>Page 12</p>
            <button class="js-btn-annuler-tfp" data-code-tfp="999">Annuler</button></div>
        </div>
      </div>
    </div>
  </div>
</div>
"""

@Test func travailAFaire() throws {
    let list = try parseTravailAFaire(travailPage)
    #expect(list.count == 2)
    let anglais = try #require(list.first)
    #expect(anglais.code == 111)
    #expect(anglais.subject == "ANGLAIS")
    #expect(anglais.codeMatiere == 222)
    #expect(anglais.dueDate == parisDate(2026, 10, 16))
    #expect(anglais.codeSeance == 333)
    #expect(anglais.givenOn == "Jeudi 24 septembre 2026")
    #expect(anglais.teacher == "Mme EXEMPLE Jeanne")
    #expect(anglais.content == "Vocabulary exercise")
    #expect(anglais.documents.map(\.name) == ["Exercice.pdf"])
    #expect(!anglais.done)
    #expect(!anglais.late)

    let maths = try #require(list.last)
    #expect(maths.done)
    #expect(maths.codeTravailFait == 999)
    #expect(maths.content == "Page 12")
}

@Test func travailAFaireWithoutFeed() throws {
    #expect(try parseTravailAFaire("<div></div>").isEmpty)
}

@Test func documentsExplorerParams() {
    let home = parseDocumentsHome("""
        <script>var currentFsParams = 'abc123==';</script>
        <div id="explorer-app-42"></div>
        """)
    #expect(home?.fsParams == "abc123==")
    #expect(home?.explorerId == "explorer-app-42")
    #expect(parseDocumentsHome("<html></html>") == nil)
}

@Test func documentFolderContent() throws {
    let entries = try parseDocumentList("""
        <table><tbody>
          <tr><td><a data-resource-type="directory" data-file-system-params="p0" data-file-system-path="up" title="..">
            <i class="icon document-level-up"></i></a></td></tr>
          <tr><td><a data-resource-type="directory" data-file-system-params="p1" data-file-system-path="L2E=" title="Bulletins">
            Bulletins <span class="text-small">(3)</span></a></td></tr>
          <tr>
            <td><i class="icon document-pdf"></i></td>
            <td><a href="/netypareo/index.php/document/telecharger/xyz/" title="Convention.pdf">Convention.pdf</a></td>
            <td>Convention</td><td>Apprenant</td><td>Le CFA</td><td>27/04/2026 à 16:19</td>
          </tr>
        </tbody></table>
        """)
    #expect(entries.count == 2)
    #expect(entries[0].isFolder)
    #expect(entries[0].name == "Bulletins")
    #expect(entries[0].count == 3)
    #expect(entries[0].path == "L2E=")
    #expect(!entries[1].isFolder)
    #expect(entries[1].name == "Convention.pdf")
    #expect(entries[1].download?.path == "/netypareo/index.php/document/telecharger/xyz/")
    #expect(entries[1].type == "Convention")
    #expect(entries[1].modified == "27/04/2026 à 16:19")
    #expect(entries[1].kind == "pdf")
}

@Test func docsLiaisonSortedNewestFirst() throws {
    let docs = try parseDocsLiaison("""
        [
          {"codeNetDocLiaisonDepot": 1, "nomDepot": "Ancien", "dateCreation": "02/09/2026",
           "emetteur": {"abregeCivilite": "M.", "nom": "Martin", "prenom": "Paul"}, "dateLu": "03/09/2026"},
          {"codeNetDocLiaisonDepot": 2, "nomDepot": "Fiche entreprise", "dateCreation": "2026-09-20 10:00:00",
           "isARetourner": true, "dateEcheance": "30/09/2026", "dateLu": null}
        ]
        """)
    #expect(docs.map(\.code) == [2, 1])
    #expect(docs[0].toReturn)
    #expect(!docs[0].read)
    #expect(docs[0].due == parisDate(2026, 9, 30))
    #expect(docs[1].sender == "M. Martin Paul")
    #expect(docs[1].read)
    #expect(try parseDocsLiaison("{}").isEmpty)
}

@Test func alternanceDayKindsFromLegendColors() throws {
    let alternance = try parseAlternance("""
        <main>
          <h1>Calendrier du 14/09/2026 au 02/07/2027</h1>
          <a class="agenda-cell" style="background-color: rgb(168,255,168);" data-date="14/09/2026" data-identifiant="150">14</a>
          <a class="agenda-cell" style="background-color: rgb(255,128,128);" data-date="21/09/2026" data-identifiant="153">21</a>
          <a class="agenda-cell" style="background-color: rgb(255,125,125);" data-date="11/11/2026" data-identifiant="151">11</a>
          <span class="agenda-cell">19</span>
          <div class="legende">
            <div class="legende-item"><span class="legende-item-color" style="background-color: #FF8080;"></span>
              <span class="legende-item-text">Présence en entreprise</span></div>
            <div class="legende-item"><span class="legende-item-color" style="background-color: #A8FFA8;"></span>
              <span class="legende-item-text">Présence au centre de formation</span></div>
            <div class="legende-item"><span class="legende-item-color" style="background-color: #FF7D7D;"></span>
              <span class="legende-item-text">Créneaux indisponibles</span></div>
          </div>
        </main>
        """)
    #expect(alternance.days == [
        parisDate(2026, 9, 14)!: .centre,
        parisDate(2026, 9, 21)!: .entreprise,
        parisDate(2026, 11, 11)!: .off,
    ])
    #expect(alternance.period == "Calendrier du 14/09/2026 au 02/07/2027")
    #expect(alternance.count(.centre) == 1)
}
