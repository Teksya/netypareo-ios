import SwiftUI
import NetypareoKit

/// Onglet « Plus » : profil, réglages des alertes et de l'agenda, documents, compte.
struct PlusView: View {
    @Environment(AppState.self) private var app
    @Environment(\.openURL) private var openURL
    // Copies locales des interrupteurs : les réglages d'AppState sont en lecture seule
    // et changent par des appels asynchrones qui peuvent être refusés.
    @State private var alerts = false
    @State private var calendar = false
    @State private var deniedMessage: String?
    @State private var showDenied = false
    @State private var confirmLogout = false

    var body: some View {
        NavigationStack {
            List {
                profileSection
                settingsSection
                formationSection
                upcomingSection
                accountSection
                logoutSection
            }
            .navigationTitle("Plus")
            .onAppear {
                alerts = app.alertsEnabled
                calendar = app.calendarEnabled
            }
            .onChange(of: alerts) { _, on in
                guard on != app.alertsEnabled else { return }
                Task { await changeAlerts(on) }
            }
            .onChange(of: calendar) { _, on in
                guard on != app.calendarEnabled else { return }
                Task { await changeCalendar(on) }
            }
            .alert("Autorisation refusée", isPresented: $showDenied) {
                Button("Ouvrir les réglages") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
                Button("Fermer", role: .cancel) {}
            } message: {
                Text(deniedMessage ?? "")
            }
        }
    }

    // MARK: - Sections

    private var profileSection: some View {
        Section {
            HStack(spacing: 16) {
                Text(initials)
                    .font(.title2.bold())
                    .foregroundStyle(.white)
                    .frame(width: 64, height: 64)
                    .background(Color.indigo.gradient, in: .circle)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(app.profile?.displayName ?? "")
                        .font(.title3.bold())
                    if let period = app.profile?.period, !period.isEmpty {
                        Text(period)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(.vertical, 4)
        }
    }

    private var settingsSection: some View {
        Section("Alertes") {
            Toggle(isOn: $alerts) {
                rowLabel("Changements de cours",
                         detail: "Vérifie ton planning environ toutes les 15 minutes, même app fermée, et te prévient si un cours est ajouté, retiré ou modifié.",
                         icon: "bell.badge")
            }
            Toggle(isOn: $calendar) {
                rowLabel("Copier dans mon agenda",
                         detail: "Ajoute un agenda « NetYParéo+ » à l'iPhone, visible dans l'app Calendrier. Il se met à jour à chaque synchronisation.",
                         icon: "calendar.badge.plus")
            }
        }
    }

    private var formationSection: some View {
        Section("Ma formation") {
            NavigationLink {
                AlternanceView()
            } label: {
                rowLabel("Alternance", detail: "Jours au centre et en entreprise sur l'année", icon: "calendar")
            }
            NavigationLink {
                DocumentsView()
            } label: {
                rowLabel("Documents", detail: "Bulletins, conventions et fichiers déposés par le CFA", icon: "folder")
            }
            NavigationLink {
                LiaisonView()
            } label: {
                rowLabel("Documents de liaison", detail: "Échanges entre le CFA, ton entreprise et toi", icon: "arrow.left.arrow.right")
            }
        }
    }

    /// Fonctions prévues mais pas encore prêtes : visibles, grisées, non cliquables.
    private var upcomingSection: some View {
        Section {
            HStack {
                Label("Notes et bulletin", systemImage: "rosette")
                Spacer()
                Text("Bientôt")
                    .font(.caption)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .overlay(Capsule().strokeBorder(.secondary))
            }
            .foregroundStyle(.secondary)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Notes et bulletin, bientôt disponible")
        } header: {
            Text("Bientôt disponible")
        } footer: {
            Text("Ces fonctions sont repérées sur NetYParéo mais pas encore testées : elles arrivent.")
        }
    }

    private var accountSection: some View {
        Section("Compte") {
            if let server = app.server {
                rowLabel("NetYParéo", detail: server.displayName, icon: "globe")
            }
            if let formation = app.profile?.formation, !formation.isEmpty {
                rowLabel("Formation", detail: formation, icon: "graduationcap")
            }
            HStack {
                rowLabel("Planning synchronisé",
                         detail: app.lastSync.map { $0.fr("d MMMM 'à' HH:mm") } ?? "Jamais",
                         icon: "arrow.triangle.2.circlepath")
                Spacer()
                if app.syncing {
                    ProgressView()
                } else {
                    Button("Synchroniser", systemImage: "arrow.clockwise") {
                        Task { await app.sync(force: true) }
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                }
            }
            if let error = app.syncError {
                Label(error, systemImage: "exclamationmark.triangle")
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
            rowLabel("Cours en mémoire", detail: "\(app.seances.count) séances, consultables hors ligne", icon: "tray.full")
        }
    }

    private var logoutSection: some View {
        Section {
            Button("Se déconnecter", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) {
                confirmLogout = true
            }
            .confirmationDialog("Se déconnecter ?", isPresented: $confirmLogout, titleVisibility: .visible) {
                Button("Se déconnecter", role: .destructive) {
                    Task { await app.logout() }
                }
            } message: {
                Text("Tes identifiants et le planning enregistrés sur ce téléphone seront effacés.")
            }
        } footer: {
            Text("NetYParéo+ est un projet non officiel, sans lien avec YMAG ni avec le CFA.")
                .frame(maxWidth: .infinity)
                .multilineTextAlignment(.center)
                .padding(.top, 8)
        }
    }

    // MARK: - Aides

    private func rowLabel(_ title: String, detail: String, icon: String) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        } icon: {
            Image(systemName: icon)
        }
    }

    private var initials: String {
        let words = (app.profile?.displayName ?? "").split(separator: " ")
        let letters = words.prefix(2).compactMap(\.first).map { String($0) }.joined()
        return letters.isEmpty ? "?" : letters.uppercased()
    }

    private func changeAlerts(_ on: Bool) async {
        let allowed = await app.setAlerts(on)
        alerts = app.alertsEnabled
        if !allowed {
            deniedMessage = "Les notifications sont bloquées : autorise-les dans les réglages de l'iPhone pour être prévenu des changements de cours."
            showDenied = true
        }
    }

    private func changeCalendar(_ on: Bool) async {
        let allowed = await app.setCalendar(on)
        // Refusé : AppState garde la copie coupée, l'interrupteur revient à sa place.
        calendar = app.calendarEnabled
        if !allowed {
            deniedMessage = "L'accès à l'agenda est refusé : autorise-le dans les réglages de l'iPhone."
            showDenied = true
        }
    }
}
