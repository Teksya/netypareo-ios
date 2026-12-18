import Foundation

/// Données fictives du mode démo : l'app se découvre sans compte NetYParéo (et la relecture d'Apple
/// peut tout vérifier). Tout est calculé autour de `now`, pour qu'il y ait toujours des cours cette semaine.
/// Liens des pièces jointes en `demo://` : l'app fabrique alors un document fictif au lieu de télécharger.
public enum DemoData {
    public static let profile = Profile(displayName: "Camille Démo", period: "Période 2026-2027", codeApprenant: 0,
                                        codeInscription: nil, formation: "BTS SIO (données fictives)")

    private static let calendar = Calendar.paris

    private static let subjects: [(subject: String, teacher: String, room: String)] = [
        ("MATHEMATIQUES / ALGO", "M. MARTIN", "SALLE 104"),
        ("ANGLAIS", "Mme GARCIA", "SALLE 210"),
        ("SLAM", "M. PETIT", "LABO INFO 1"),
        ("CULTURE GENERALE ET EXPRESSION", "Mme BERNARD", "SALLE 102"),
        ("SISR", "M. ROUX", "LABO RESEAU"),
        ("CULTURE ECONOMIQUE JURIDIQUE ET MANAGERIALE", "Mme LEROY", "SALLE 108"),
        ("CYBERSECURITE", "M. FAURE", "LABO INFO 2"),
    ]

    /// Horaires des quatre cours d'une journée au centre (heure, minute, durée en minutes).
    private static let slots = [(8, 0, 120), (10, 15, 120), (13, 30, 120), (15, 45, 90)]

    /// Alternance : deux semaines au centre (dont la semaine en cours), deux en entreprise.
    public static func kind(of day: Date, now: Date) -> DayKind? {
        let weekday = calendar.component(.weekday, from: day)
        if weekday == 1 || weekday == 7 { return nil }
        let weeks = calendar.dateComponents([.weekOfYear], from: monday(of: now), to: monday(of: day)).weekOfYear ?? 0
        // Un jour férié fictif, pour montrer le cas « indisponible ».
        if weeks == 4 && weekday == 2 { return .off }
        return ((weeks % 4) + 4) % 4 < 2 ? .centre : .entreprise
    }

    private static func monday(of day: Date) -> Date {
        let start = calendar.startOfDay(for: day)
        let weekday = calendar.component(.weekday, from: start)
        return calendar.date(byAdding: .day, value: -((weekday + 5) % 7), to: start)!
    }

    private static func day(_ offset: Int, from now: Date) -> Date {
        calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: now))!
    }

    private static func frenchDate(_ date: Date, _ pattern: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "fr_FR")
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = pattern
        return formatter.string(from: date)
    }

    // MARK: - Planning

    public static func seances(around now: Date) -> [Seance] {
        var seances: [Seance] = []
        for offset in -21...42 {
            let date = day(offset, from: now)
            guard kind(of: date, now: now) == .centre else { continue }
            let weekday = calendar.component(.weekday, from: date)
            let dayNumber = Int(date.timeIntervalSince1970 / 86_400)
            for (i, slot) in slots.enumerated() {
                // Mercredi après-midi libre : la vue Jour montre alors un après-midi sans cours.
                if weekday == 4 && i >= 2 { continue }
                let course = subjects[(dayNumber + i * 3) % subjects.count]
                let start = calendar.date(bySettingHour: slot.0, minute: slot.1, second: 0, of: date)!
                let code = dayNumber * 10 + i
                seances.append(Seance(uid: "demo-\(code)", codeSeance: code, subject: course.subject,
                                      teachers: course.teacher, room: course.room, group: "BTS SIO 1 - GR1",
                                      start: start, end: start.addingTimeInterval(TimeInterval(slot.2 * 60))))
            }
        }
        return seances
    }

    private static let lessons: [String: (title: String, content: String)] = [
        "MATHEMATIQUES / ALGO": ("Suites numériques", "Suites arithmétiques et géométriques\n• Exercices 1 à 4 page 52"),
        "ANGLAIS": ("Job interview", "Vocabulaire de l'entretien d'embauche\n• Jeu de rôle en binôme"),
        "SLAM": ("Requêtes SQL", "Jointures et regroupements\n• TP sur la base « bibliothèque »"),
        "CULTURE GENERALE ET EXPRESSION": ("Le travail", "Étude d'un texte de Simone Weil\n• Synthèse à préparer"),
        "SISR": ("VLAN", "Configuration de VLAN sur un commutateur\n• Compte rendu de TP à rendre"),
        "CULTURE ECONOMIQUE JURIDIQUE ET MANAGERIALE": ("Le contrat de travail", "Les différents contrats\n• Cas pratique : l'apprentissage"),
        "CYBERSECURITE": ("Mots de passe", "Hachage et salage\n• Démonstration d'une attaque par dictionnaire"),
    ]

    private static func lesson(for seance: Seance) -> CahierEntry? {
        guard let lesson = lessons[seance.subject] else { return nil }
        return CahierEntry(
            title: lesson.title, content: lesson.content, subject: seance.subject,
            when: frenchDate(seance.start, "EEEE d MMMM yyyy 'de' HH'h'mm") + frenchDate(seance.end, " 'à' HH'h'mm"),
            date: seance.start, teacher: seance.teachers, codeSeance: seance.codeSeance,
            resources: seance.subject == "SLAM" ? [DocumentLink(name: "TP-SQL.pdf", path: "demo://TP-SQL.pdf")] : []
        )
    }

    public static func seanceDetail(code: Int, now: Date) -> SeanceDetail {
        guard let seance = seances(around: now).first(where: { $0.codeSeance == code }) else {
            return SeanceDetail(title: "Cours", infos: [], cahiers: [])
        }
        return SeanceDetail(
            title: "\(seance.subject) de \(frenchDate(seance.start, "HH'h'mm")) à \(frenchDate(seance.end, "HH'h'mm"))",
            infos: [.init(label: "Groupe(s)", value: seance.group), .init(label: "Formateur(s)", value: seance.teachers),
                    .init(label: "Salle(s)", value: seance.room), .init(label: "Matériel(s)", value: "Vidéoprojecteur")],
            cahiers: lesson(for: seance).map { [$0] } ?? []
        )
    }

    // MARK: - Pages

    /// Cahier de textes : les cours des trois dernières semaines et de la semaine à venir.
    public static func cahier(now: Date) -> [CahierEntry] {
        seances(around: now)
            .filter { $0.start > day(-21, from: now) && $0.start < day(7, from: now) && $0.codeSeance! % 2 == 0 }
            .compactMap(lesson(for:))
            .sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
    }

    /// Travail à faire ; `done` contient les codes déclarés faits pendant la démo.
    public static func travail(now: Date, done: Set<Int>) -> [TravailAFaire] {
        let items: [(code: Int, subject: Int, due: Int, content: String, file: String?, handIn: Bool)] = [
            (9001, 4, -1, "Rendre le compte rendu du TP sur les VLAN.", nil, true),
            (9002, 0, 2, "Exercices 1 à 4 page 52 sur les suites.", "Exercices-suites.pdf", false),
            (9003, 1, 5, "Préparer une présentation de ton entreprise en anglais (2 minutes).", nil, false),
            (9004, 2, 9, "Terminer les requêtes 5 à 10 du TP « bibliothèque ».", "TP-SQL.pdf", false),
            (9005, 3, 12, "Lire le texte de Simone Weil et en faire une synthèse.", nil, false),
        ]
        return items.map { item in
            let course = subjects[item.subject]
            let given = day(item.due - 7, from: now)
            return TravailAFaire(
                code: item.code, subject: course.subject, codeMatiere: item.subject, dueDate: day(item.due, from: now),
                givenOn: frenchDate(given, "EEEE d MMMM yyyy").capitalized, teacher: course.teacher, content: item.content,
                documents: item.file.map { [DocumentLink(name: $0, path: "demo://\($0)")] } ?? [],
                late: item.due < 0, done: done.contains(item.code),
                codeTravailFait: done.contains(item.code) ? item.code : nil, toHandIn: item.handIn
            )
        }
    }

    public static func absences(now: Date) -> [Absence] {
        let first = frenchDate(day(-30, from: now), "dd/MM/yyyy"), second = frenchDate(day(-9, from: now), "dd/MM/yyyy")
        return [
            Absence(from: second, to: second, duration: "2h00", reason: "Retard de transport", detail: "Justifiée"),
            Absence(from: first, to: first, duration: "7h00", reason: "Maladie", detail: "Certificat médical fourni"),
        ]
    }

    public static func documents(folder: String?) -> [DocEntry] {
        func file(_ name: String, _ type: String, _ kind: String) -> DocEntry {
            DocEntry(name: name, isFolder: false, download: DocumentLink(name: name, path: "demo://\(name)"),
                     type: type, modified: "02/09/2026 à 10:00", kind: kind)
        }
        switch folder {
        case "bulletins":
            return [file("Bulletin semestre 1.pdf", "Bulletin", "pdf"), file("Bulletin semestre 2.pdf", "Bulletin", "pdf")]
        case "conventions":
            return [file("Contrat d'apprentissage.pdf", "Contrat", "pdf")]
        default:
            return [
                DocEntry(name: "Bulletins", isFolder: true, count: 2, path: "bulletins"),
                DocEntry(name: "Conventions", isFolder: true, count: 1, path: "conventions"),
                file("Règlement intérieur.pdf", "Règlement", "pdf"),
            ]
        }
    }

    public static func liaisons(now: Date) -> [DocLiaison] {
        [
            DocLiaison(code: 3, name: "Fiche d'évaluation en entreprise", created: day(-3, from: now),
                       sender: "Mme LEROY Claire", toReturn: true, due: day(10, from: now)),
            DocLiaison(code: 2, name: "Calendrier des examens blancs", created: day(-12, from: now),
                       sender: "M. MARTIN Paul", read: true),
            DocLiaison(code: 1, name: "Livret d'accueil de l'apprenti", created: day(-60, from: now),
                       sender: "Le CFA", read: true),
        ]
    }

    public static func liaisonDetail(code: Int) -> (text: String, documents: [DocumentLink]) {
        switch code {
        case 3:
            ("Merci de faire remplir cette fiche par ton tuteur et de la retourner avant la date indiquée.",
             [DocumentLink(name: "Fiche-evaluation.pdf", path: "demo://Fiche-evaluation.pdf")])
        case 2:
            ("Les examens blancs auront lieu pendant la prochaine période au centre. Le planning détaillé est joint.",
             [DocumentLink(name: "Examens-blancs.pdf", path: "demo://Examens-blancs.pdf")])
        default:
            ("Bienvenue au CFA. Tu trouveras dans ce livret les informations utiles pour ton année.", [])
        }
    }

    public static let gradePeriods = [GradePeriod(code: 1, name: "1er Semestre"), GradePeriod(code: 2, name: "2ème Semestre"),
                                      GradePeriod(code: -1, name: "Année scolaire")]

    public static func notes(now: Date, period: Int = -1) -> [GradeSubject] {
        // Second semestre pas encore commencé : relevé vide.
        if period == 2 { return [] }
        func grade(_ days: Int, _ teacher: String, _ type: String, _ theme: String, _ coef: String, _ value: String) -> Grade {
            Grade(date: day(days, from: now), teacher: teacher, type: type, theme: theme, coefficient: coef, value: value)
        }
        return [
            GradeSubject(name: "U3 - MATHEMATIQUES", grades: [
                grade(-60, "M. MARTIN", "Evaluation écrite", "Suites numériques", "2", "14,50/20"),
                grade(-20, "M. MARTIN", "Evaluation écrite", "Probabilités", "2", "11,00/20"),
                grade(-1, "M. MARTIN", "Evaluation écrite", "Logique", "1", ""),
            ], average: "12,75", groupAverage: "11,40", minAverage: "6,50", maxAverage: "17,25"),
            GradeSubject(name: "U2 - ANGLAIS", grades: [
                grade(-45, "Mme GARCIA", "Evaluation orale", "Job interview", "1", "16,00/20"),
                grade(-12, "Mme GARCIA", "Evaluation écrite", "Compréhension écrite", "1", "Absent justifié"),
            ], average: "16,00", groupAverage: "13,10", minAverage: "8,00", maxAverage: "18,50"),
            GradeSubject(name: "U5 - SLAM", grades: [
                grade(-30, "M. PETIT", "Travaux Pratiques", "Requêtes SQL", "3", "17,50/20"),
            ], average: "17,50", groupAverage: "12,80", minAverage: "7,00", maxAverage: "19,00"),
        ]
    }

    /// Calendrier de l'année scolaire en cours (de septembre à début juillet).
    public static func alternance(now: Date) -> Alternance {
        let year = calendar.component(.year, from: now) - (calendar.component(.month, from: now) < 8 ? 1 : 0)
        let start = parisDate(year, 9, 1)!, end = parisDate(year + 1, 7, 3)!
        var days: [Date: DayKind] = [:]
        var date = start
        while date <= end {
            if let kind = kind(of: date, now: now) { days[date] = kind }
            date = calendar.date(byAdding: .day, value: 1, to: date)!
        }
        return Alternance(days: days, period: "Calendrier du \(frenchDate(start, "dd/MM/yyyy")) au \(frenchDate(end, "dd/MM/yyyy"))")
    }
}
