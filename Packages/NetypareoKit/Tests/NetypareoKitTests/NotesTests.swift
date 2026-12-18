import Foundation
import Testing
@testable import NetypareoKit

/// Extrait fictif de la page du relevé de notes, même structure que NetYParéo.
private let releve = """
<div class="liste-devoirs-inscription-par-matiere-view">
 <div class="liste-devoirs-par-matiere" data-code-matiere="1001">
  <div class="category-header"><div class="category-header-title"> U4 - MATHEMATIQUES </div></div>
  <table id="tableau-note-1" class="table table-striped-decorator">
   <thead class="table-head"><tr class="table-row"><td>Formateur / Date</td><td>Type évaluation</td><td>Thème</td><td>Coeff.</td><td>Note ou motif d'absence</td></tr></thead>
   <tbody class="table-body">
    <tr class="table-row">
     <td class="table-cell"><span class="sticker" data-tooltip-content="M. MARTIN Paul">MP</span>le 03/10/2026 </td>
     <td class="table-cell"><div class="ellipsis"> 2- Evaluation écrite </div></td>
     <td class="table-cell"><div class="ellipsis"><span data-tooltip-content="DS n°1"> DS n°1 : l&#039;essentiel </span></div></td>
     <td class="table-cell"><div> 2 </div></td>
     <td class="table-cell"><div class="ellipsis"> 14,50/20 </div></td>
    </tr>
    <tr class="table-row">
     <td class="table-cell"><span class="sticker" data-tooltip-content="M. MARTIN Paul">MP</span>le 17/12/2026 </td>
     <td class="table-cell"><div class="ellipsis"> 2- Evaluation écrite </div></td>
     <td class="table-cell"><div class="ellipsis"><span data-tooltip-content=""> </span></div></td>
     <td class="table-cell"><div> </div></td>
     <td class="table-cell"><div class="ellipsis"> </div></td>
    </tr>
   </tbody>
  </table>
  <div class="section"><div class="section-title">Moyenne</div>
   <table class="table table-info-decorator"><tbody class="table-body">
    <tr class="table-row"><td class="table-cell text-bold">Moyenne de l'apprenant</td><td class="table-cell"> 14,50 </td></tr>
    <tr class="table-row"><td class="table-cell">Moyenne du groupe</td><td class="table-cell"> 11,20 </td></tr>
    <tr class="table-row"><td class="table-cell">Moyenne minimale</td><td class="table-cell"> 6,00 </td></tr>
    <tr class="table-row"><td class="table-cell">Moyenne maximale</td><td class="table-cell"> 18,00 </td></tr>
   </tbody></table>
  </div>
 </div>
 <div class="liste-devoirs-par-matiere" data-code-matiere="1002">
  <div class="category-header"><div class="category-header-title"> U1 - ANGLAIS </div></div>
  <table class="table table-striped-decorator"><tbody class="table-body"></tbody></table>
 </div>
</div>
"""

private let relevePage = """
<script>
    var view, persistence;
    var listeMatieresParPeriode = [{"codePeriodeEvaluation":501,"nomPeriodeEvaluation":"1er Semestre","listeMatieres":[{"codeMatiere":-1,"nomMatiere":"Toutes les mati\\u00e8res"},{"codeMatiere":12,"nomMatiere":"MATHS"}]},{"codePeriodeEvaluation":502,"nomPeriodeEvaluation":"2\\u00e8me Semestre","listeMatieres":[]},{"codePeriodeEvaluation":-1,"nomPeriodeEvaluation":"Ann\\u00e9e scolaire","listeMatieres":[]}];
    var cacheReleveNotes = {};
</script>
"""

@Suite struct NotesTests {
    @Test func parsesPeriods() {
        let periods = parseGradePeriods(relevePage)
        #expect(periods.map(\.code) == [501, 502, -1])
        #expect(periods.map(\.name) == ["1er Semestre", "2ème Semestre", "Année scolaire"])
        #expect(parseGradePeriods("<html></html>").isEmpty)
    }

    @Test func parsesSubjectsGradesAndAverages() throws {
        let subjects = try parseReleveNotes(releve)
        #expect(subjects.map(\.name) == ["U4 - MATHEMATIQUES", "U1 - ANGLAIS"])
        let maths = subjects[0]
        #expect(maths.grades.count == 2)
        let first = maths.grades[0]
        #expect(first.date == parisDate(2026, 10, 3))
        #expect(first.teacher == "M. MARTIN Paul")
        #expect(first.type == "Evaluation écrite")
        #expect(first.theme == "DS n°1 : l'essentiel")
        #expect(first.coefficient == "2")
        #expect(first.value == "14,50/20")
        #expect(maths.grades[1].value.isEmpty)
        #expect(maths.average == "14,50")
        #expect(maths.groupAverage == "11,20")
        #expect(maths.minAverage == "6,00" && maths.maxAverage == "18,00")
        #expect(subjects[1].grades.isEmpty && subjects[1].average.isEmpty)
    }
}
