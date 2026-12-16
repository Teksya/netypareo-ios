import SwiftUI
import NetypareoKit

/// Connexion à NetYParéo, puis code de double authentification si le site en demande un.
struct LoginView: View {
    @Environment(AppState.self) private var app
    /// L'adresse du portail du CFA : l'app marche avec n'importe quelle instance NetYParéo.
    @State private var serverText = ""
    @State private var username = ""
    @State private var password = ""
    @State private var showPassword = false
    @State private var code = ""
    /// Défi en cours : on affiche alors l'étape du code au lieu des identifiants.
    @State private var challenge: OtpChallenge?
    @State private var busy = false
    @State private var errorText: String?
    @FocusState private var focus: Field?

    private enum Field { case server, username, password, code }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                header
                VStack(alignment: .leading, spacing: 16) {
                    if let challenge {
                        otpStep(challenge)
                    } else {
                        credentials
                    }
                    if let errorText {
                        Label(errorText, systemImage: "exclamationmark.circle.fill")
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                }
                .padding(20)
                .glassEffect(.regular, in: .rect(cornerRadius: 28))
                .animation(.smooth, value: challenge)
                .animation(.smooth, value: errorText)

                Label("Tes identifiants restent chiffrés sur ce téléphone. L'app parle directement à NetYParéo.",
                      systemImage: "lock.shield")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: 440)
            .padding(24)
            .frame(maxWidth: .infinity)
        }
        .onAppear {
            // Après une déconnexion, l'adresse déjà utilisée est reproposée.
            if serverText.isEmpty, let server = app.server {
                serverText = server.basePath == "/netypareo/index.php" ? server.displayName : server.origin + server.basePath
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .background {
            LinearGradient(colors: [Color.indigo.opacity(0.25), Color(.systemBackground)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: "graduationcap.fill")
                .font(.system(size: 56, weight: .semibold))
                .foregroundStyle(Color.indigo.gradient)
                .accessibilityHidden(true)
                .padding(.bottom, 16)
            Text("NetYParéo+")
                .font(.largeTitle.bold())
            Text("Ton emploi du temps, ton cahier de textes et tes absences, sans passer par le site.")
                .foregroundStyle(.secondary)
        }
        .padding(.top, 40)
    }

    // MARK: - Identifiants

    private var credentials: some View {
        VStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                field(icon: "globe") {
                    TextField("Adresse NetYParéo", text: $serverText, prompt: Text("netypareo.mon-cfa.fr"))
                        .textContentType(.URL)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.next)
                        .focused($focus, equals: .server)
                        .onSubmit { focus = .username }
                }
                Text("L'adresse du portail de ton CFA, telle qu'elle s'affiche dans ton navigateur.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
            }
            field(icon: "person") {
                TextField("Identifiant", text: $username)
                    .textContentType(.username)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.next)
                    .focused($focus, equals: .username)
                    .onSubmit { focus = .password }
            }
            field(icon: "lock") {
                Group {
                    if showPassword {
                        TextField("Mot de passe", text: $password)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    } else {
                        SecureField("Mot de passe", text: $password)
                    }
                }
                .textContentType(.password)
                .submitLabel(.go)
                .focused($focus, equals: .password)
                .onSubmit { Task { await submit() } }
                Button(showPassword ? "Masquer" : "Afficher", systemImage: showPassword ? "eye.slash" : "eye") {
                    showPassword.toggle()
                }
                .labelStyle(.iconOnly)
                .foregroundStyle(.secondary)
            }
            primaryButton("Se connecter") { Task { await submit() } }
                .disabled(username.trimmingCharacters(in: .whitespaces).isEmpty || password.isEmpty)
        }
        .disabled(busy)
    }

    private func submit() async {
        let user = username.trimmingCharacters(in: .whitespaces)
        guard !busy, !user.isEmpty, !password.isEmpty else { return }
        // Identifiants de démonstration (donnés à la relecture d'Apple) : mode démo, quelle que soit l'adresse.
        if user == "user" && password == "userpass" { return app.startDemo() }
        guard let server = NetypareoServer(serverText) else {
            errorText = "Adresse NetYParéo invalide. Copie celle de ton navigateur, par exemple netypareo.mon-cfa.fr."
            focus = .server
            return
        }
        focus = nil
        busy = true
        errorText = nil
        defer { busy = false }
        do {
            // Connexion réussie : AppState passe seul à l'écran principal.
            challenge = try await app.login(server: server, username: user, password: password)
            if challenge != nil { focus = .code }
        } catch {
            errorText = AppState.message(for: error)
        }
    }

    // MARK: - Double authentification

    private func otpStep(_ challenge: OtpChallenge) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Label("Code de vérification", systemImage: "message")
                .font(.headline)
            Text(challenge.message.isEmpty ? "NetYParéo t'a envoyé un code." : challenge.message)
                .foregroundStyle(.secondary)
            field(icon: "number") {
                TextField("Code", text: $code)
                    .textContentType(.oneTimeCode)
                    .keyboardType(.numberPad)
                    .font(.title2.monospacedDigit())
                    .tracking(6)
                    .focused($focus, equals: .code)
                    .onSubmit { Task { await submitOtp(challenge) } }
            }
            primaryButton("Valider") { Task { await submitOtp(challenge) } }
                .disabled(code.trimmingCharacters(in: .whitespaces).isEmpty)
            Button("Annuler") {
                self.challenge = nil
                code = ""
                errorText = nil
            }
            .frame(maxWidth: .infinity)
        }
        .disabled(busy)
    }

    private func submitOtp(_ current: OtpChallenge) async {
        let value = code.trimmingCharacters(in: .whitespaces)
        guard !busy, !value.isEmpty else { return }
        busy = true
        errorText = nil
        defer { busy = false }
        do {
            // Un nouveau défi signifie que le code n'a pas été accepté : on redemande.
            challenge = try await app.submitOtp(current, code: value)
            code = ""
        } catch {
            errorText = AppState.message(for: error)
        }
    }

    // MARK: - Éléments communs

    private func field<Content: View>(icon: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .foregroundStyle(.secondary)
                .frame(width: 24)
                .accessibilityHidden(true)
            content()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(Color(.secondarySystemBackground), in: .rect(cornerRadius: 14))
    }

    private func primaryButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ZStack {
                Text(title).opacity(busy ? 0 : 1)
                if busy { ProgressView().tint(.white) }
            }
            .font(.headline)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
        }
        .buttonStyle(.glassProminent)
        .controlSize(.large)
    }
}
