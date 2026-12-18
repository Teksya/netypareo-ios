import Foundation

/// Un cours de l'emploi du temps.
public struct Seance: Codable, Hashable, Sendable {
    public var uid: String
    /// Code NetYParéo de la séance, utile pour ouvrir son détail. Nil si inconnu.
    public var codeSeance: Int?
    public var subject: String
    public var teachers: String
    public var room: String
    public var group: String
    public var start: Date
    public var end: Date

    public init(uid: String, codeSeance: Int?, subject: String, teachers: String, room: String, group: String, start: Date, end: Date) {
        self.uid = uid
        self.codeSeance = codeSeance
        self.subject = subject
        self.teachers = teachers
        self.room = room
        self.group = group
        self.start = start
        self.end = end
    }

    public var duration: TimeInterval { end.timeIntervalSince(start) }
}

/// Détail d'une séance (modale NetYParéo).
public struct SeanceDetail: Hashable, Sendable {
    public var title: String
    /// Groupe(s), Formateur(s), Salle(s)... dans l'ordre du site. Les valeurs "-" sont retirées.
    public var infos: [Info]
    public var cahiers: [CahierEntry]

    public struct Info: Hashable, Sendable {
        public var label: String
        public var value: String
    }
}

/// Une entrée du cahier de textes.
public struct CahierEntry: Hashable, Sendable {
    public var title: String
    public var content: String
    public var subject = ""
    public var when = ""
    /// Début de la séance, si connu.
    public var date: Date?
    public var teacher = ""
    public var codeSeance: Int?
    public var resources: [DocumentLink] = []
}

public struct DocumentLink: Hashable, Sendable {
    public var name: String
    /// Chemin relatif à l'hôte, ex. /netypareo/index.php/document/telecharger/xxx/
    public var path: String
}

public struct Absence: Hashable, Sendable {
    public var from: String
    public var to: String
    public var duration: String
    public var reason: String
    public var detail: String
}

/// Identité et identifiants lus après la connexion.
public struct Profile: Codable, Hashable, Sendable {
    public var displayName: String
    public var period: String
    public var codeApprenant: Int
    public var codeInscription: Int?
    public var formation: String

    public init(displayName: String, period: String, codeApprenant: Int, codeInscription: Int?, formation: String) {
        self.displayName = displayName
        self.period = period
        self.codeApprenant = codeApprenant
        self.codeInscription = codeInscription
        self.formation = formation
    }
}

/// Un travail à faire donné pendant un cours.
public struct TravailAFaire: Hashable, Sendable {
    public var code: Int
    public var subject: String
    public var codeMatiere: Int?
    /// Jour pour lequel le travail est à faire.
    public var dueDate: Date
    /// Date du cours pendant lequel il a été donné, telle qu'affichée par le site.
    public var givenOn = ""
    public var codeSeance: Int?
    public var teacher = ""
    public var content: String
    public var documents: [DocumentLink] = []
    /// Rangé par le site dans la partie "en retard".
    public var late = false
    /// Déclaré comme fait ; `codeTravailFait` sert alors à annuler.
    public var done = false
    public var codeTravailFait: Int?
    /// Le formateur attend un rendu (fichier) : ça se fait sur le site.
    public var toHandIn = false
}

/// Un dossier ou un fichier de l'espace Documents.
public struct DocEntry: Hashable, Sendable {
    public var name: String
    public var isFolder: Bool
    /// Nombre de fichiers annoncé par le site pour un dossier, s'il l'affiche.
    public var count: Int?
    /// Pour ouvrir un dossier : paramètres signés et chemin (base64) fournis par le site.
    public var fsParams: String?
    public var path: String?
    /// Pour un fichier : lien de téléchargement.
    public var download: DocumentLink?
    public var type = ""
    public var modified = ""
    /// Type d'icône du site (pdf, word, image...).
    public var kind = ""
}

/// Un document de liaison (envoyé par le CFA ou l'entreprise, parfois à retourner).
public struct DocLiaison: Hashable, Sendable {
    public var code: Int
    public var name: String
    public var created: Date?
    public var sender = ""
    public var toReturn = false
    public var read = false
    public var returned = false
    public var due: Date?
}

/// Type d'une journée du calendrier de formation.
public enum DayKind: String, Codable, Sendable {
    case centre, entreprise, off
}

/// Calendrier de formation (alternance centre / entreprise) de l'inscription en cours.
public struct Alternance: Hashable, Sendable {
    /// Jours ouvrés de la période (minuit, heure de Paris), avec leur type. Les jours absents ne sont pas renseignés.
    public var days: [Date: DayKind]
    /// "Calendrier du 14/09/2026 au 02/07/2027" tel qu'affiché par le site.
    public var period = ""

    public func count(_ kind: DayKind) -> Int { days.values.filter { $0 == kind }.count }
}

/// Une note du relevé : `value` vaut « 15,50/20 », un motif d'absence, ou reste vide (devoir pas encore noté).
public struct Grade: Hashable, Sendable {
    public var date: Date?
    public var teacher: String
    public var type: String
    public var theme: String
    public var coefficient: String
    public var value: String
}

/// Les notes d'une matière sur l'année, avec ses moyennes (vides si NetYParéo ne les donne pas).
public struct GradeSubject: Hashable, Sendable {
    public var name: String
    public var grades: [Grade]
    public var average: String
    public var groupAverage: String
    public var minAverage: String
    public var maxAverage: String
}

/// Période d'évaluation (semestre, ou -1 pour l'année scolaire).
public struct GradePeriod: Hashable, Sendable {
    public var code: Int
    public var name: String
}
