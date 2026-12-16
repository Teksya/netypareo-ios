import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import SwiftSoup

/// Erreur à montrer telle quelle à l'utilisateur.
public struct NetypareoError: LocalizedError, Sendable {
    public var message: String
    /// Identifiants refusés, ou session impossible à rétablir.
    public var isAuth = false

    public init(_ message: String, isAuth: Bool = false) {
        self.message = message
        self.isAuth = isAuth
    }

    public var errorDescription: String? { message }
}

/// Formulaire de double authentification renvoyé après le login.
public struct OtpChallenge: Sendable, Hashable {
    public var action: String
    public var fields: [String: String]
    public var codeField: String
    public var message: String
}

public enum LoginResult: Sendable {
    case success
    case needsOtp(OtpChallenge)
}

/// Accès HTTP à NetYParéo : cookies de session, décodage, reconnexion automatique.
///
/// Voir docs/netypareo-api.md du dépôt cfai-netypareo-plus pour la carte des endpoints.
/// Le certificat intermédiaire manquant du serveur (Sectigo DV R36) n'a pas besoin d'être
/// embarqué ici : iOS va le chercher seul, comme les navigateurs.
public actor NetypareoClient {
    private let session: URLSession
    private let noRedirect: URLSession
    private let cookies: HTTPCookieStorage
    /// Nil tant que l'utilisateur n'a pas saisi l'adresse de son NetYParéo.
    private var server: NetypareoServer?

    /// Appelé quand la session a expiré : doit se reconnecter et renvoyer true si c'est réussi.
    private var onSessionExpired: (@Sendable () async -> Bool)?

    public init(server: NetypareoServer? = nil, cookies: HTTPCookieStorage = .shared) {
        self.server = server
        let config = URLSessionConfiguration.default
        config.httpCookieStorage = cookies
        config.httpCookieAcceptPolicy = .always
        config.timeoutIntervalForRequest = 30
        config.httpAdditionalHeaders = ["User-Agent": "NetYPareoPlus/0.4 (iOS; SwiftUI)"]
        self.cookies = cookies
        session = URLSession(configuration: config)
        noRedirect = URLSession(configuration: config, delegate: NoRedirect(), delegateQueue: nil)
    }

    /// Change d'instance : les cookies de l'ancienne ne servent plus.
    public func setServer(_ server: NetypareoServer) {
        if server != self.server { clearCookies() }
        self.server = server
    }

    public func setSessionExpiredHandler(_ handler: @escaping @Sendable () async -> Bool) {
        onSessionExpired = handler
    }

    // MARK: - Authentification

    public func login(username: String, password: String) async throws -> LoginResult {
        clearCookies()
        let loginPage = try await rawGet("/")
        let doc = try SwiftSoup.parse(loginPage.text)
        guard let form = doc.one("form[action*=/authentication/]"),
              let token = form.one("input[name=token_csrf]")?.attribute("value")
        else { throw NetypareoError("Page de connexion NetYParéo introuvable.") }

        let response = try await post("/authentication/", [
            "login": username,
            "password": password,
            "screenWidth": "412",
            "screenHeight": "915",
            "token_csrf": token,
            "btnSeConnecter": "",
        ], followRedirects: false)
        return try await followLogin(response)
    }

    public func submitOtp(_ challenge: OtpChallenge, code: String) async throws -> LoginResult {
        var fields = challenge.fields
        fields[challenge.codeField] = code
        let response = try await post(challenge.action, fields, followRedirects: false)
        return try await followLogin(response)
    }

    /// Après le POST : un échec redirige vers /login/{codeErreur}/, un succès vers l'accueil
    /// (ou vers l'écran de double authentification).
    private func followLogin(_ response: Page) async throws -> LoginResult {
        let location = response.location ?? ""
        if location.contains("/login/") {
            let page = try await rawGet(location)
            let error = cleanText(try SwiftSoup.parse(page.text).one(".alert, .error, [class*=erreur], [class*=error]")?.textContent)
            throw NetypareoError(error.isEmpty ? "Identifiant ou mot de passe incorrect." : error, isAuth: true)
        }
        let next = location.isEmpty ? response : try await rawGet(location)
        if let otp = try parseOtp(next.text) { return .needsOtp(otp) }
        let home = try await rawGet("/apprenant/accueil")
        if let otp = try parseOtp(home.text) { return .needsOtp(otp) }
        let hasProfile = try SwiftSoup.parse(home.text).one(".user-info-label") != nil
        if home.status != 200 || !hasProfile {
            throw NetypareoError("NetYParéo a refusé la connexion.", isAuth: true)
        }
        return .success
    }

    private func parseOtp(_ html: String) throws -> OtpChallenge? {
        let doc = try SwiftSoup.parse(html)
        guard let form = doc.one("#twofa-form") else { return nil }
        var fields: [String: String] = [:]
        var codeField: String?
        for input in form.all("input") {
            guard let name = input.attribute("name") else { continue }
            if input.id() == "js-twofa-code" {
                codeField = name
            } else if !input.hasClass("js-twofa-digit") {
                fields[name] = input.attribute("value") ?? ""
            }
        }
        return OtpChallenge(
            action: form.attribute("action") ?? "/authentication/",
            fields: fields,
            codeField: codeField ?? "code",
            message: cleanText(doc.one("#js-twofa-region")?.textContent)
        )
    }

    public func logout() async {
        _ = try? await rawGet("/logout/")
        clearCookies()
    }

    public func keepAlive() async {
        _ = try? await rawGet("/rester-connecter/")
    }

    private func clearCookies() {
        guard let origin = server.flatMap({ URL(string: $0.origin) }) else { return }
        for cookie in cookies.cookies(for: origin) ?? [] { cookies.deleteCookie(cookie) }
    }

    // MARK: - Requêtes avec reconnexion automatique

    /// Texte d'une page protégée. Se reconnecte une fois si la session a expiré.
    public func getText(_ path: String) async throws -> String {
        try await authed { try await self.rawGet(path) }.text
    }

    public func postText(_ path: String, _ data: [String: String]) async throws -> String {
        try await authed { try await self.post(path, data, ajax: true) }.text
    }

    /// Texte brut sans session (flux iCal).
    public func getPublicText(_ url: String) async throws -> String {
        try await rawGet(url).text
    }

    /// Télécharge une pièce jointe (`/netypareo/index.php/document/telecharger/{token}/`) dans le dossier temporaire.
    /// Si le serveur renvoie une page HTML au lieu du fichier, la session a expiré : on se reconnecte une fois.
    public func download(path: String, fileName: String) async throws -> URL {
        var (data, response) = try await fetch(path)
        if isHtml(response) {
            if try await sessionAlive() { throw NetypareoError("Pièce jointe introuvable sur NetYParéo.") }
            guard await onSessionExpired?() == true else { throw NetypareoError("Session expirée. Reconnecte-toi.", isAuth: true) }
            (data, response) = try await fetch(path)
            if isHtml(response) { throw NetypareoError("Pièce jointe introuvable sur NetYParéo.") }
        }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pieces-jointes", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let safe = fileName.replacingMatches("[\\\\/:*?\"<>|]", with: "_").trimmed
        let file = dir.appendingPathComponent(safe.isEmpty ? "document" : safe)
        try data.write(to: file)
        return file
    }

    /// Sans session, NetYParéo répond 404 (ou la page de login) : on vérifie alors la session,
    /// on se reconnecte si besoin, puis on rejoue la requête une fois.
    private func authed(_ request: @Sendable () async throws -> Page) async throws -> Page {
        var page = try await request()
        if page.status != 404 && !isLoginPage(page.text) { return page }
        if try await sessionAlive() { throw NetypareoError("Cette page n'existe pas (ou plus) sur NetYParéo.") }
        guard await onSessionExpired?() == true else { throw NetypareoError("Session expirée. Reconnecte-toi.", isAuth: true) }
        page = try await request()
        if page.status == 404 { throw NetypareoError("Cette page n'existe pas (ou plus) sur NetYParéo.") }
        if isLoginPage(page.text) { throw NetypareoError("Session expirée. Reconnecte-toi.", isAuth: true) }
        return page
    }

    private func sessionAlive() async throws -> Bool {
        let page = try await rawGet("/rester-connecter/", ajax: true)
        return page.status == 200 && page.text.contains("success")
    }

    private func isLoginPage(_ html: String) -> Bool { html.contains((server?.basePath ?? "") + "/authentication/") }

    // MARK: - HTTP

    struct Page: Sendable {
        var text: String
        var status: Int
        var location: String?
    }

    private func url(_ path: String) throws -> URL {
        // Le flux iCal est une adresse complète : il se lit même sans instance choisie.
        if path.hasPrefix("http"), let url = URL(string: path) { return url }
        guard let server else { throw NetypareoError("Indique d'abord l'adresse de ton NetYParéo.") }
        guard let url = server.url(path) else { throw NetypareoError("Adresse NetYParéo invalide.") }
        return url
    }

    private func rawGet(_ path: String, ajax: Bool = false) async throws -> Page {
        var request = URLRequest(url: try url(path))
        if ajax { request.setValue("XMLHttpRequest", forHTTPHeaderField: "X-Requested-With") }
        return try await send(request, followRedirects: true)
    }

    private func post(_ path: String, _ data: [String: String], ajax: Bool = false, followRedirects: Bool = true) async throws -> Page {
        var request = URLRequest(url: try url(path))
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        if ajax { request.setValue("XMLHttpRequest", forHTTPHeaderField: "X-Requested-With") }
        request.httpBody = Data(formEncode(data).utf8)
        return try await send(request, followRedirects: followRedirects)
    }

    private func send(_ request: URLRequest, followRedirects: Bool) async throws -> Page {
        let (data, response) = try await (followRedirects ? session : noRedirect).data(for: request)
        guard let http = response as? HTTPURLResponse else { throw NetypareoError("Réponse NetYParéo illisible.") }
        if http.statusCode >= 500 { throw NetypareoError("NetYParéo est indisponible (erreur \(http.statusCode)).") }
        return Page(text: decode(data, http), status: http.statusCode, location: http.value(forHTTPHeaderField: "Location"))
    }

    private func fetch(_ path: String) async throws -> (Data, HTTPURLResponse) {
        let (data, response) = try await session.data(for: URLRequest(url: try url(path)))
        guard let http = response as? HTTPURLResponse else { throw NetypareoError("Réponse NetYParéo illisible.") }
        return (data, http)
    }

    private func isHtml(_ response: HTTPURLResponse) -> Bool {
        (response.value(forHTTPHeaderField: "Content-Type") ?? "").contains("text/html")
    }

    /// Les pages HTML sont en windows-1252, le JSON en UTF-8.
    private func decode(_ data: Data, _ response: HTTPURLResponse) -> String {
        let type = (response.value(forHTTPHeaderField: "Content-Type") ?? "").lowercased()
        if type.contains("1252") || type.contains("iso-8859") { return decodeCp1252(data) }
        return String(decoding: data, as: UTF8.self)
    }
}

/// Corps `application/x-www-form-urlencoded`.
func formEncode(_ data: [String: String]) -> String {
    var allowed = CharacterSet.alphanumerics
    allowed.insert(charactersIn: "-._* ")
    func encode(_ s: String) -> String {
        (s.addingPercentEncoding(withAllowedCharacters: allowed) ?? s).replacingOccurrences(of: " ", with: "+")
    }
    return data.sorted { $0.key < $1.key }.map { "\(encode($0.key))=\(encode($0.value))" }.joined(separator: "&")
}

/// Garde la réponse 302 du login pour lire où elle mène.
private final class NoRedirect: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}
