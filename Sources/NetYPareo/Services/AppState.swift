import Foundation
import Observation
import NetypareoKit

enum AppTab: Hashable {
    case planning, travail, cahier, absences, plus
}

/// État global de l'app : session, profil, emploi du temps enregistré.
@MainActor
@Observable
final class AppState {
    static let shared = AppState()

    enum Status { case loading, loggedOut, loggedIn }

    var status = Status.loading
    /// L'instance NetYParéo du CFA, saisie à la connexion.
    private(set) var server = PlanningStore.server
    var profile: Profile?
    /// Mode démo : données fictives, aucun appel réseau (découverte de l'app, relecture d'Apple).
    private(set) var isDemo = UserDefaults.standard.bool(forKey: Keys.demo)
    private var demoDone: Set<Int> = []
    var seances: [Seance] = []
    var lastSync: Date?
    var syncing = false
    var syncError: String?

    /// Onglet affiché, et cours à ouvrir après un appui sur une notification.
    var tab = AppTab.planning
    var openRequest: OpenRequest?

    /// Alertes de changement de cours (synchronisation en arrière-plan et notifications).
    private(set) var alertsEnabled = UserDefaults.standard.object(forKey: Keys.alerts) as? Bool ?? true
    /// Copie du planning dans le calendrier du téléphone.
    private(set) var calendarEnabled = CalendarMirror.enabled

    /// Disposition du planning choisie (jour, 3 jours, semaine, liste).
    var planningLayout: String? {
        get { UserDefaults.standard.string(forKey: Keys.planningLayout) }
        set { UserDefaults.standard.set(newValue, forKey: Keys.planningLayout) }
    }

    private let client = NetypareoClient()
    private let pages = PageCache(directory: URL.applicationSupportDirectory.appendingPathComponent("pages", isDirectory: true))
    private var keepAlive: Task<Void, Never>?
    private var prefetched: Set<Int> = []

    private init() {
        Task {
            await client.setSessionExpiredHandler { await AppState.relogin() }
            if let server { await client.setServer(server) }
            restore()
        }
    }

    private func restore() {
        if isDemo { return startDemo() }
        guard server != nil, Keychain.get(Keys.username) != nil, let saved = PlanningStore.profile else {
            status = .loggedOut
            return
        }
        profile = saved
        seances = PlanningStore.read() ?? []
        lastSync = PlanningStore.lastSync
        status = .loggedIn
        startKeepAlive()
        Task { await scheduleAlerts() }
        Task { await sync() }
    }

    // MARK: - Connexion

    /// Renvoie un défi de double authentification si le site en demande un, sinon nil (connexion réussie).
    func login(server: NetypareoServer, username: String, password: String) async throws -> OtpChallenge? {
        await client.setServer(server)
        let result = try await client.login(username: username, password: password)
        self.server = server
        PlanningStore.server = server
        Keychain.set(Keys.username, username)
        Keychain.set(Keys.password, password)
        return try await afterLogin(result)
    }

    func submitOtp(_ challenge: OtpChallenge, code: String) async throws -> OtpChallenge? {
        try await afterLogin(try await client.submitOtp(challenge, code: code))
    }

    private func afterLogin(_ result: LoginResult) async throws -> OtpChallenge? {
        if case .needsOtp(let challenge) = result { return challenge }
        try await loadProfile()
        status = .loggedIn
        startKeepAlive()
        Task { await scheduleAlerts() }
        Task { await sync(force: true) }
        return nil
    }

    func startDemo() {
        isDemo = true
        UserDefaults.standard.set(true, forKey: Keys.demo)
        profile = DemoData.profile
        seances = DemoData.seances(around: Date())
        lastSync = Date()
        status = .loggedIn
    }

    nonisolated private static func relogin() async -> Bool {
        guard let user = Keychain.get(Keys.username), let password = Keychain.get(Keys.password) else { return false }
        // Un autre client suffit : les cookies de session sont partagés (HTTPCookieStorage.shared).
        guard case .success = try? await NetypareoClient(server: PlanningStore.server).login(username: user, password: password) else { return false }
        return true
    }

    func logout() async {
        keepAlive?.cancel()
        BackgroundSync.cancel()
        CalendarMirror.disable()
        if !isDemo { await client.logout() }
        isDemo = false
        demoDone = []
        Keychain.deleteAll()
        await pages.clear()
        if let domain = Bundle.main.bundleIdentifier { UserDefaults.standard.removePersistentDomain(forName: domain) }
        PlanningStore.server = server
        profile = nil
        seances = []
        lastSync = nil
        prefetched = []
        alertsEnabled = true
        calendarEnabled = false
        tab = .planning
        status = .loggedOut
    }

    private func startKeepAlive() {
        keepAlive?.cancel()
        keepAlive = Task { [client] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(600))
                await client.keepAlive()
            }
        }
    }

    /// Programme la tâche de fond. L'autorisation de notifier n'est demandée qu'une fois :
    /// si elle est refusée, l'interrupteur de l'onglet « Plus » permet de la redemander.
    private func scheduleAlerts() async {
        guard alertsEnabled else { return BackgroundSync.cancel() }
        if !UserDefaults.standard.bool(forKey: Keys.alertsAsked) {
            UserDefaults.standard.set(true, forKey: Keys.alertsAsked)
            await PlanningNotifications.requestPermission()
        }
        BackgroundSync.schedule()
    }

    /// Active ou coupe les alertes. Renvoie false si les notifications sont refusées.
    func setAlerts(_ enabled: Bool) async -> Bool {
        alertsEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: Keys.alerts)
        guard enabled else {
            BackgroundSync.cancel()
            return true
        }
        let allowed = await PlanningNotifications.requestPermission()
        BackgroundSync.schedule()
        return allowed
    }

    /// Active ou coupe la copie dans le calendrier. Renvoie false si l'accès au calendrier est refusé.
    func setCalendar(_ enabled: Bool) async -> Bool {
        defer { calendarEnabled = CalendarMirror.enabled }
        guard enabled else {
            CalendarMirror.disable()
            return true
        }
        return await CalendarMirror.enable(seances)
    }

    private func loadProfile() async throws {
        let accueil = try parseAccueil(try await client.getText("/apprenant/accueil"))
        guard let code = accueil.codeApprenant else { throw NetypareoError("Impossible de lire ton profil apprenant.") }
        let inscription = try parseInscription(try await client.getText("/apprenant/assiduite/"))
        let profile = Profile(displayName: accueil.name, period: accueil.period, codeApprenant: code,
                              codeInscription: inscription.codeInscription, formation: inscription.formation)
        self.profile = profile
        PlanningStore.profile = profile
    }

    // MARK: - Emploi du temps (flux iCal, sans session une fois l'adresse connue)

    func sync(force: Bool = false) async {
        if isDemo { return }
        if syncing { return }
        if !force, let lastSync, Date().timeIntervalSince(lastSync) < 60 { return }
        guard let profile else { return }
        syncing = true
        syncError = nil
        defer { syncing = false }
        do {
            var url = Keychain.get(Keys.ical)
            if url == nil {
                let modal = try await client.getText("/planning/modal-icalendar-ressource/7500/\(profile.codeApprenant)")
                guard let found = parseIcalUrl(modal) else { throw NetypareoError("Lien iCalendar introuvable.") }
                Keychain.set(Keys.ical, found)
                url = found
            }
            let fresh = parseIcal(try await client.getPublicText(url!), codeApprenant: profile.codeApprenant)
            let changes = try PlanningStore.save(fresh)
            seances = fresh
            lastSync = PlanningStore.lastSync
            if alertsEnabled { await PlanningNotifications.show(changes) }
            await CalendarMirror.sync(fresh)
        } catch {
            syncError = Self.message(for: error)
        }
    }

    /// Relit le planning enregistré, qui a pu être mis à jour par la tâche de fond.
    func reloadCache() {
        if isDemo { return }
        seances = PlanningStore.read() ?? seances
        lastSync = PlanningStore.lastSync ?? lastSync
    }

    func seances(on day: Date) -> [Seance] {
        seances.filter { $0.start.isSameDay(as: day) }
    }

    // MARK: - Données à la demande (session requise)

    /// Version enregistrée d'abord (affichage immédiat, même hors ligne), puis version à jour
    /// seulement si la page a changé. Si le réseau échoue après la version enregistrée, le flux
    /// se termine par l'erreur : l'écran garde les données et signale qu'elles ne sont peut-être plus à jour.
    private func cached<T: Sendable>(_ key: String, fetch: @escaping @Sendable () async throws -> String,
                                     parse: @escaping @Sendable (String) throws -> T) -> AsyncThrowingStream<T, Error> {
        let pages = pages
        return AsyncThrowingStream { continuation in
            let task = Task.detached {
                do {
                    let saved = await pages.read(key)
                    var shown = false
                    if let saved, let value = try? parse(saved) {
                        continuation.yield(value)
                        shown = true
                    }
                    let fresh = try await fetch()
                    // Page identique à celle affichée : rien à redessiner.
                    if !(shown && fresh == saved) {
                        let value = try parse(fresh)
                        await pages.write(key, fresh)
                        continuation.yield(value)
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// Flux d'une seule valeur, pour le mode démo.
    private func demo<T: Sendable>(_ value: T) -> AsyncThrowingStream<T, Error> {
        AsyncThrowingStream { $0.yield(value); $0.finish() }
    }

    private var codeApprenant: Int { profile?.codeApprenant ?? 0 }

    func seanceDetail(_ codeSeance: Int) -> AsyncThrowingStream<SeanceDetail, Error> {
        if isDemo { return demo(DemoData.seanceDetail(code: codeSeance, now: Date())) }
        let path = "/planning/seance/\(codeSeance)/7500/\(codeApprenant)"
        return cached("seance-\(codeSeance)", fetch: { [client] in try await client.getText(path) }, parse: parseSeanceDetail)
    }

    /// Télécharge en arrière-plan le détail des cours d'un jour (une fois par ouverture de l'app) :
    /// leur fiche s'ouvre ensuite directement complète.
    func prefetchSeanceDetails(_ day: Date) async {
        guard profile != nil, !isDemo else { return }
        for code in seances(on: day).compactMap(\.codeSeance) where !prefetched.contains(code) {
            prefetched.insert(code)
            do {
                for try await _ in seanceDetail(code) {}
            } catch {
                prefetched.remove(code)
                return
            }
        }
    }

    func absences() -> AsyncThrowingStream<[Absence], Error> {
        if isDemo { return demo(DemoData.absences(now: Date())) }
        return cached("absences", fetch: { [client] in try await client.getText("/apprenant/assiduite/") }, parse: parseAbsences)
    }

    func cahierDeTextes() -> AsyncThrowingStream<[CahierEntry], Error> {
        if isDemo { return demo(DemoData.cahier(now: Date())) }
        return cached("cahier", fetch: { [client] in try await client.getText("/pedagogie/apprenant/bilan/consultation-libre-cdt/") },
               parse: parseCahierDeTextes)
    }

    func travailAFaire() -> AsyncThrowingStream<[TravailAFaire], Error> {
        if isDemo { return demo(DemoData.travail(now: Date(), done: demoDone)) }
        return cached("travail", fetch: { [client] in try await client.getText("/travail-a-faire/") }, parse: parseTravailAFaire)
    }

    /// Périodes d'évaluation (semestres et année scolaire), lues sur la page du relevé.
    func gradePeriods() -> AsyncThrowingStream<[GradePeriod], Error> {
        if isDemo { return demo(DemoData.gradePeriods) }
        return cached("notes-periodes", fetch: { [client] in try await client.getText("/evaluation/releve-notes/apprenant/") },
                      parse: parseGradePeriods)
    }

    /// Relevé de notes d'une période ; -1 pour l'année scolaire.
    func notes(period: Int) -> AsyncThrowingStream<[GradeSubject], Error> {
        if isDemo { return demo(DemoData.notes(now: Date(), period: period)) }
        let inscription = profile?.codeInscription
        return cached("notes-\(period)", fetch: { [client] in
            guard let inscription else { throw NetypareoError("Inscription introuvable : déconnecte-toi puis reconnecte-toi.") }
            return try await client.getText("/evaluation/releve-notes/liste-devoirs-inscription-par-matiere/\(inscription)/\(period)/")
        }, parse: parseReleveNotes)
    }

    /// Écrit sur NetYParéo : le travail passe en « fait » (annulable).
    func declarerFait(_ taf: TravailAFaire) async throws {
        if isDemo { demoDone.insert(taf.code); return }
        _ = try await client.postText("/travail-a-faire/declarer-fait/", [
            "codeNetTravailAFaire": "\(taf.code)",
            "codeApprenant": "\(codeApprenant)",
        ])
    }

    func annulerFait(_ taf: TravailAFaire) async throws {
        if isDemo { demoDone.remove(taf.code); return }
        _ = try await client.postText("/travail-a-faire/supprimer-travail/", [
            "codeNetTravailFaitPar": taf.codeTravailFait.map(String.init) ?? "",
        ])
    }

    /// Contenu d'un dossier de l'espace Documents ; `folder` nil pour la racine.
    /// La racine demande d'abord la page de l'explorateur pour ses paramètres signés.
    func documents(_ folder: DocEntry? = nil) -> AsyncThrowingStream<[DocEntry], Error> {
        if isDemo { return demo(DemoData.documents(folder: folder?.path)) }
        let fsParams = folder?.fsParams, path = folder?.path
        return cached("docs-\(path ?? "racine")", fetch: { [client] in
            guard let home = parseDocumentsHome(try await client.getText("/apprenant/documents/")) else {
                throw NetypareoError("Espace Documents illisible.")
            }
            return try await client.postText("/document/liste/", [
                "explorerId": home.explorerId,
                "fsParams": fsParams ?? home.fsParams,
                "showFileMenu": "1",
                "path": path ?? Data("[null,null]".utf8).base64EncodedString(),
            ])
        }, parse: parseDocumentList)
    }

    /// Calendrier de formation : jours au centre, en entreprise ou indisponibles, sur l'année.
    func alternance() -> AsyncThrowingStream<Alternance, Error> {
        if isDemo { return demo(DemoData.alternance(now: Date())) }
        let path = "/apprenant/calendrier/\(codeApprenant)/"
        return cached("alternance", fetch: { [client] in try await client.getText(path) }, parse: parseAlternance)
    }

    /// Documents de liaison des 365 derniers jours.
    func docsLiaison() -> AsyncThrowingStream<[DocLiaison], Error> {
        if isDemo { return demo(DemoData.liaisons(now: Date())) }
        let now = Date()
        let from = now.adding(days: -365).fr("dd/MM/yyyy"), to = now.adding(days: 1).fr("dd/MM/yyyy")
        return cached("liaison", fetch: { [client] in
            try await client.postText("/pedagogie/documents-liaison/lister-ressource/ajax/", [
                "filtrePublication": "all",
                "filtreDocument": "all",
                "periodePublication": "dates",
                "dateDebRecherche": from,
                "dateFinRecherche": to,
            ])
        }, parse: parseDocsLiaison)
    }

    func docLiaisonDetail(_ code: Int) -> AsyncThrowingStream<LiaisonDetail, Error> {
        if isDemo {
            let detail = DemoData.liaisonDetail(code: code)
            return demo(LiaisonDetail(text: detail.text, documents: detail.documents))
        }
        return cached("liaison-\(code)", fetch: { [client] in try await client.getText("/pedagogie/documents-liaison/detail/\(code)") },
               parse: { html in let d = try parseDocLiaisonDetail(html); return LiaisonDetail(text: d.text, documents: d.documents) })
    }

    /// Télécharge une pièce jointe ; à ouvrir avec Quick Look.
    func download(_ link: DocumentLink) async throws -> URL {
        if link.path.hasPrefix("demo://") { return try DemoFile.make(name: link.name) }
        return try await client.download(path: link.path, fileName: link.name)
    }

    static func message(for error: Error) -> String {
        if let error = error as? NetypareoError { return error.message }
        print("NetYParéo erreur : \(type(of: error))")
        return "Connexion à NetYParéo impossible. Vérifie ton réseau."
    }
}

struct LiaisonDetail: Sendable {
    var text: String
    var documents: [DocumentLink]
}
