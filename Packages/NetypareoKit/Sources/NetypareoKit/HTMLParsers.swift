import Foundation
import SwiftSoup

// Lecture des pages NetYParéo. Voir docs/netypareo-api.md du dépôt cfai-netypareo-plus.
// Les sélecteurs sont ceux de lib/data/parsers.dart (app Flutter) : garder les deux en phase.

extension Element {
    /// Descendants seulement, comme `querySelector` : `select` de SwiftSoup inclut l'élément lui-même.
    func all(_ css: String) -> [Element] { ((try? select(css).array()) ?? []).filter { $0 !== self } }
    func one(_ css: String) -> Element? { all(css).first }
    /// Valeur d'un attribut, nil s'il est absent.
    func attribute(_ key: String) -> String? { hasAttr(key) ? try? attr(key) : nil }
    var textContent: String { (try? text()) ?? "" }
}

/// Texte riche (paragraphes, listes) vers texte brut avec retours à la ligne.
func richText(_ element: Element?) -> String {
    guard let element else { return "" }
    var out = ""
    func walk(_ node: Node) {
        if let text = node as? TextNode {
            out += text.getWholeText().replacingMatches("\\s+", with: " ")
            return
        }
        guard let el = node as? Element else { return }
        let tag = el.tagName()
        if tag == "br" {
            out += "\n"
            return
        }
        if tag == "li" { out += "\n• " }
        for child in el.getChildNodes() { walk(child) }
        if ["p", "div", "ul", "ol", "h1", "h2", "h3"].contains(tag) { out += "\n" }
    }
    walk(element)
    return out.components(separatedBy: "\n")
        .map { $0.trimmingCharacters(in: .whitespaces) }
        .joined(separator: "\n")
        .replacingMatches("\\n{2,}", with: "\n")
        .trimmed
}

private func documentLinks(_ root: Element) -> [DocumentLink] {
    root.all("a[href*=/document/telecharger/]").compactMap { a in
        a.attribute("href").map { DocumentLink(name: cleanText(a.textContent), path: $0) }
    }
}

private func int(_ text: String?) -> Int? { text.flatMap { Int($0) } }

/// Profil à partir de la page d'accueil (nom, période, code apprenant).
public func parseAccueil(_ html: String) throws -> (name: String, period: String, codeApprenant: Int?) {
    let doc = try SwiftSoup.parse(html)
    let label = doc.one(".user-info-label")
    let period = cleanText(label?.one("span")?.textContent)
    let name = cleanText(label?.textNodes().map { $0.getWholeText() }.joined(separator: " "))
    var code: Int?
    for a in doc.all("a[href]") {
        if let m = a.attribute("href")?.firstMatch("/apprenant/(?:bulletin|calendrier)/(\\d+)/") {
            code = int(m[1])
            break
        }
    }
    if code == nil {
        code = int((try? doc.outerHtml())?.firstMatch("/apprenant/photo/\\d+/(\\d+)")?[1] ?? nil)
    }
    return (name, period, code)
}

/// Code et libellé de l'inscription courante (page Assiduité).
public func parseInscription(_ html: String) throws -> (codeInscription: Int?, formation: String) {
    let doc = try SwiftSoup.parse(html)
    let field = doc.one("[name=codeInscription]")
    var code = int(field?.attribute("value"))
    var formation = ""
    if let field, field.tagName() == "select" {
        let option = field.one("option[selected]") ?? field.one("option")
        code = code ?? int(option?.attribute("value"))
        formation = cleanText(option?.textContent)
    }
    if formation.isEmpty {
        formation = cleanText(doc.body()?.textContent).firstMatch("inscription (.+?) \\(\\d{4}-\\d{4}\\)")?[1] ?? ""
    }
    return (code, formation)
}

public func parseIcalUrl(_ html: String) -> String? {
    html.firstMatch("https?://[^\\s\"<>]+/planning/ical/[A-Za-z0-9-]+/?")?[0]
}

public func parseAbsences(_ html: String) throws -> [Absence] {
    let doc = try SwiftSoup.parse(html)
    guard let table = doc.all("table").first(where: { cleanText($0.one("thead")?.textContent).contains("Motif") })
    else { return [] }
    return table.all("tbody tr").compactMap { row in
        let cells = row.all("td").map { cleanText($0.textContent) }
        guard cells.count >= 4 else { return nil }
        return Absence(from: cells[0], to: cells[1], duration: cells[2], reason: cells[3], detail: cells.count > 4 ? cells[4] : "")
    }
}

public func parseSeanceDetail(_ html: String) throws -> SeanceDetail {
    let doc = try SwiftSoup.parse(html)
    let title = cleanText(doc.one(".modal-title")?.textContent)
    var infos: [SeanceDetail.Info] = []
    for row in doc.all(".section-content .row") {
        let columns = row.children().array().filter { $0.hasClass("columns") }
        for i in stride(from: 0, to: columns.count - 1, by: 2) {
            let value = richText(columns[i + 1]).replacingOccurrences(of: "\n", with: ", ")
            if !value.isEmpty && value != "-" {
                infos.append(.init(label: cleanText(columns[i].textContent), value: value))
            }
        }
    }
    let cahiers = doc.all(".js-net-cahier").map { cahier in
        CahierEntry(
            title: cleanText(cahier.one(".category-header-title")?.textContent),
            content: richText(cahier.one(".formated-text")),
            resources: documentLinks(cahier)
        )
    }
    return SeanceDetail(title: title, infos: infos, cahiers: cahiers)
}

/// Page "Consultation libre" du cahier de textes.
public func parseCahierDeTextes(_ html: String) throws -> [CahierEntry] {
    let doc = try SwiftSoup.parse(html)
    var entries: [CahierEntry] = []
    for matiere in doc.all(".js-matiere") {
        let subject = cleanText(matiere.one(".category-header-title")?.textContent)
        for cahier in matiere.all(".js-cahier") {
            let seanceLink = cahier.one("[data-code-seance]")
            let info = cleanText(cahier.one(".net-cahier-info")?.textContent)
            // data-node-list-sort : début de la séance, en secondes Unix.
            let timestamp = int(seanceLink?.attribute("data-node-list-sort"))
            entries.append(CahierEntry(
                title: cleanText(cahier.one(".category-header-title")?.textContent),
                content: richText(cahier.one(".formated-text")),
                subject: subject,
                when: cleanText(seanceLink?.textContent),
                date: timestamp.map { Date(timeIntervalSince1970: TimeInterval($0)) },
                teacher: info.firstMatch(" par (.+)$")?[1] ?? "",
                codeSeance: int(seanceLink?.attribute("data-code-seance")),
                resources: documentLinks(cahier)
            ))
        }
    }
    // Le plus récent d'abord.
    return entries.sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
}

/// Page `/travail-a-faire/` : groupes par jour d'échéance, précédés de titres
/// "Aujourd'hui", "A venir" (et "En retard" quand il y en a).
public func parseTravailAFaire(_ html: String) throws -> [TravailAFaire] {
    let doc = try SwiftSoup.parse(html)
    guard let feed = doc.one(".newsfeed-by-day") else { return [] }
    var result: [TravailAFaire] = []
    var section = ""
    for child in feed.children().array() {
        if child.tagName() == "h1" {
            section = cleanText(child.textContent).lowercased()
            continue
        }
        guard child.hasClass("newsfeed-group"),
              let day = child.one(".newsfeed-group-title")?.textContent.firstMatch("(\\d{2})/(\\d{2})/(\\d{4})"),
              let due = parisDate(int(day[3]) ?? 0, int(day[2]) ?? 0, int(day[1]) ?? 0)
        else { continue }
        for item in child.all(".js-taf-apprenant") {
            guard let code = int(item.attribute("data-code-taf")) else { continue }
            let body = item.one(".newsfeed-item-body")
            let seanceLink = body?.one("a[data-code-seance]")
            // La consigne, sans les documents ni les boutons.
            let consigne = body?.one(".margin-top-1lh")?.copy() as? Element
            for element in consigne?.all(".section, button, .text-right") ?? [] { try? element.remove() }
            let undo = item.one(".js-btn-annuler-tfp")
            result.append(TravailAFaire(
                code: code,
                subject: cleanText(item.one(".newsfeed-item-header > div")?.textContent),
                codeMatiere: int(item.attribute("data-code-matiere")),
                dueDate: due,
                givenOn: cleanText(seanceLink?.textContent),
                codeSeance: int(seanceLink?.attribute("data-code-seance")),
                teacher: cleanText(body?.one("b")?.textContent),
                content: richText(consigne),
                documents: documentLinks(item),
                late: section.contains("retard"),
                done: undo != nil,
                codeTravailFait: int(undo?.attribute("data-code-tfp")),
                toHandIn: item.one(".js-btn-rendre-taf, .btn-edit-tfp") != nil
            ))
        }
    }
    return result
}

/// Page `/apprenant/documents/` : paramètres signés de l'explorateur, à renvoyer à `/document/liste/`.
public func parseDocumentsHome(_ page: String) -> (fsParams: String, explorerId: String)? {
    guard let fs = page.firstMatch("currentFsParams\\s*=\\s*'([^']+)'")?[1],
          let explorer = page.firstMatch("explorer-app-\\d+")?[0]
    else { return nil }
    return (fs, explorer)
}

/// Contenu d'un dossier (`/document/liste/`) : dossiers d'abord, puis fichiers.
public func parseDocumentList(_ html: String) throws -> [DocEntry] {
    let doc = try SwiftSoup.parse(html)
    var entries: [DocEntry] = []
    for row in doc.all("tbody tr") {
        let cells = row.all("td")
        if let folder = row.one("a[data-resource-type=directory]") {
            // La ligne "Dossier précédent" : la navigation se fait dans l'application.
            if row.one(".document-level-up") != nil { continue }
            let count = (folder.one(".text-small")?.textContent ?? "").firstMatch("\\((\\d+)\\)")?[1]
            entries.append(DocEntry(
                name: cleanText(folder.attribute("title") ?? folder.textContent),
                isFolder: true,
                count: int(count),
                fsParams: folder.attribute("data-file-system-params"),
                path: folder.attribute("data-file-system-path")
            ))
            continue
        }
        guard let link = row.one("a[href*=/document/telecharger/]"), let href = link.attribute("href") else { continue }
        let name = cleanText(link.attribute("title") ?? link.textContent)
        let classes = (try? row.one(".icon")?.className()) ?? ""
        let icon = classes.split(separator: " ").first { $0.hasPrefix("document-") } ?? ""
        entries.append(DocEntry(
            name: name,
            isFolder: false,
            download: DocumentLink(name: name, path: href),
            type: cells.count > 2 ? cleanText(cells[2].textContent) : "",
            modified: cells.count > 5 ? cleanText(cells[5].textContent) : "",
            kind: String(icon.dropFirst("document-".count))
        ))
    }
    return entries
}

/// Détail d'un document de liaison : texte et pièces jointes.
public func parseDocLiaisonDetail(_ html: String) throws -> (text: String, documents: [DocumentLink]) {
    let doc = try SwiftSoup.parse(html)
    guard let body = doc.one(".modal-body, .content-body, body") else { return ("", []) }
    let clone = body.copy() as? Element
    for element in clone?.all("script, style, button, a[href*=/document/telecharger/]") ?? [] { try? element.remove() }
    return (richText(clone).replacingMatches("\\n{3,}", with: "\n\n").trimmed, documentLinks(body))
}

/// Calendrier de formation (`/apprenant/calendrier/{codeApprenant}/`).
///
/// Chaque jour est une case `a[data-date][data-identifiant]` colorée ; la légende associe ces
/// couleurs à « Présence au centre de formation », « Présence en entreprise » ou « Créneaux
/// indisponibles ». Les types sont retrouvés par la couleur, pour ne pas dépendre des codes.
public func parseAlternance(_ html: String) throws -> Alternance {
    let doc = try SwiftSoup.parse(html)

    func rgb(_ style: String) -> String? {
        if let hex = style.firstMatch("#([0-9a-fA-F]{6})")?[1] {
            return stride(from: 0, to: 6, by: 2).map { i -> String in
                let start = hex.index(hex.startIndex, offsetBy: i)
                return String(Int(hex[start..<hex.index(start, offsetBy: 2)], radix: 16) ?? 0)
            }.joined(separator: ",")
        }
        guard let m = style.firstMatch("rgb\\(\\s*(\\d+)\\s*,\\s*(\\d+)\\s*,\\s*(\\d+)\\s*\\)") else { return nil }
        return "\(m[1] ?? ""),\(m[2] ?? ""),\(m[3] ?? "")"
    }

    func kind(of label: String) -> DayKind? {
        let l = label.lowercased()
        if l.contains("centre") { return .centre }
        if l.contains("entreprise") { return .entreprise }
        if l.contains("indisponible") || l.contains("férié") || l.contains("ferme") { return .off }
        return nil
    }

    var legend: [String: DayKind] = [:]
    for item in doc.all(".legende-item") {
        if let color = rgb(item.one(".legende-item-color")?.attribute("style") ?? ""),
           let kind = kind(of: item.one(".legende-item-text")?.textContent ?? "") {
            legend[color] = kind
        }
    }

    var days: [Date: DayKind] = [:]
    for cell in doc.all("[data-date][data-identifiant]") {
        guard let d = cell.attribute("data-date")?.firstMatch("^(\\d{2})/(\\d{2})/(\\d{4})$"),
              let color = rgb(cell.attribute("style") ?? ""), let kind = legend[color],
              let date = parisDate(int(d[3]) ?? 0, int(d[2]) ?? 0, int(d[1]) ?? 0)
        else { continue }
        days[date] = kind
    }

    let period = doc.body()?.textContent.firstMatch("Calendrier du \\d{2}/\\d{2}/\\d{4} au \\d{2}/\\d{2}/\\d{4}")?[0]
    return Alternance(days: days, period: period ?? "")
}

/// Relevé de notes de l'année (`/evaluation/releve-notes/liste-devoirs-inscription-par-matiere/{inscription}/-1/`) :
/// un bloc par matière, avec le tableau des devoirs puis celui des moyennes.
public func parseReleveNotes(_ html: String) throws -> [GradeSubject] {
    let doc = try SwiftSoup.parse(html)
    return doc.all(".liste-devoirs-par-matiere").map { block in
        let grades: [Grade] = block.all("table.table-striped-decorator tbody tr").compactMap { row -> Grade? in
            let cells = row.all("td")
            guard cells.count >= 5 else { return nil }
            let date = cells[0].textContent.firstMatch("(\\d{2})/(\\d{2})/(\\d{4})").flatMap { m in
                Int(m[3] ?? "").flatMap { year in parisDate(year, Int(m[2] ?? "") ?? 1, Int(m[1] ?? "") ?? 1) }
            }
            return Grade(
                date: date,
                teacher: cleanText(cells[0].one("[data-tooltip-content]")?.attribute("data-tooltip-content")),
                // « 2- Evaluation écrite » : le numéro de type n'apporte rien.
                type: cleanText(cells[1].textContent).replacingMatches("^\\d+\\s*-\\s*", with: ""),
                theme: cleanText(cells[2].textContent),
                coefficient: cleanText(cells[3].textContent),
                value: cleanText(cells[4].textContent)
            )
        }
        var averages: [String: String] = [:]
        for row in block.all("table.table-info-decorator tr") {
            let cells = row.all("td").map { cleanText($0.textContent) }
            if cells.count >= 2 { averages[cells[0]] = cells[1] }
        }
        return GradeSubject(
            name: cleanText(block.one(".category-header-title")?.textContent),
            grades: grades,
            average: averages["Moyenne de l'apprenant"] ?? "",
            groupAverage: averages["Moyenne du groupe"] ?? "",
            minAverage: averages["Moyenne minimale"] ?? "",
            maxAverage: averages["Moyenne maximale"] ?? ""
        )
    }
}

/// Périodes d'évaluation de la page du relevé (`/evaluation/releve-notes/apprenant/`) : elles sont dans un script,
/// `var listeMatieresParPeriode = [{"codePeriodeEvaluation":…,"nomPeriodeEvaluation":"1er Semestre",…}, …];`.
public func parseGradePeriods(_ html: String) -> [GradePeriod] {
    guard let json = html.firstMatch("listeMatieresParPeriode\\s*=\\s*(\\[.*?\\]);\\s*$",
                                     options: [.dotMatchesLineSeparators, .anchorsMatchLines])?[1],
          let list = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [[String: Any]]
    else { return [] }
    return list.compactMap { item in
        guard let code = (item["codePeriodeEvaluation"] as? NSNumber)?.intValue,
              let name = item["nomPeriodeEvaluation"] as? String else { return nil }
        return GradePeriod(code: code, name: name)
    }
}
