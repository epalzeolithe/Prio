import SwiftUI

struct OnboardingView: View {
    @EnvironmentObject var store: TaskStore
    @State private var clientID = AuthConfig.clientID
    @State private var working = false
    @State private var error: String?
    @State private var showSetup = false
    private let signer = WebSignIn()

    var body: some View {
        ScrollView {
            VStack(spacing: 26) {
                AppLogo(size: 96).padding(.top, 40)
                VStack(spacing: 8) {
                    Text("Prio").font(.system(size: 40, weight: .bold, design: .rounded))
                    Text("Microsoft To Do, avec de vraies priorités.")
                        .font(.title3).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
                VStack(alignment: .leading, spacing: 14) {
                    feature("flag.fill", Priority.p1.color, "Priorités P1 · P2 · P3", "Stockées dans le titre : visibles aussi dans l'app To Do officielle.")
                    feature("star.fill", Theme.favorite, "Favoris & widgets", "Écran d'accueil, écran verrouillé et tableau de bord CarPlay.")
                    feature("text.badge.plus", .teal, "Saisie en langage naturel", "« Appeler Paul demain 15h p1 ! #Travail »")
                    feature("network", .indigo, "Serveur sur votre réseau", "Gérez vos tâches depuis n'importe quel navigateur (Mac).")
                }
                .frame(maxWidth: 460)

                VStack(spacing: 12) {
                    Button { Task { await signIn() } } label: {
                        HStack { if working { ProgressView().controlSize(.small) }; Text("Se connecter avec Microsoft").fontWeight(.semibold) }
                            .frame(maxWidth: .infinity).padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent).controlSize(.large)
                    .disabled(working)

                    DisclosureGroup(isExpanded: $showSetup) { setup } label: {
                        Label(clientID.isEmpty ? "Configurer l'accès Microsoft (requis une fois)" : "Identifiant d'application configuré", systemImage: clientID.isEmpty ? "key" : "checkmark.seal.fill")
                            .font(.callout)
                    }
                    Button("Essayer avec des données de démonstration") { Task { await store.useDemo() } }
                        .buttonStyle(.bordered).controlSize(.large)
                    if let error { Text(error).font(.callout).foregroundStyle(.red).multilineTextAlignment(.center) }
                }
                .frame(maxWidth: 460)
                .padding(.bottom, 40)
            }
            .padding(.horizontal, 24)
            .frame(maxWidth: .infinity)
        }
        .background(
            LinearGradient(colors: [Theme.accent.opacity(0.14), Theme.accent2.opacity(0.06), .clear], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
        )
    }

    private var setup: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Microsoft impose d'enregistrer l'app (gratuit, 2 minutes) :").font(.callout)
            VStack(alignment: .leading, spacing: 4) {
                Text("1. portal.azure.com › Inscriptions d'applications › Nouvelle")
                Text("2. Comptes : « Tous les comptes Microsoft… et personnels »")
                Text("3. URI de redirection (Client public/natif) :")
                Text(AuthConfig.redirectURI).font(.system(.caption, design: .monospaced)).textSelection(.enabled)
                Text("4. Autorisations API › Graph › Déléguées : Tasks.ReadWrite, User.Read")
                Text("5. Copiez l'ID d'application (client) ci-dessous")
            }.font(.caption).foregroundStyle(.secondary)
            TextField("ID d'application (client)", text: $clientID)
                .textFieldStyle(.roundedBorder)
                .autocorrectionDisabled()
                #if os(iOS)
                .textInputAutocapitalization(.never)
                #endif
                .onChange(of: clientID) { _, v in AuthConfig.clientID = v }
        }
        .padding(.top, 8)
    }

    private func feature(_ symbol: String, _ tint: Color, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol).font(.title3).foregroundStyle(tint).frame(width: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(text).font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }

    private func signIn() async {
        error = nil
        if AuthConfig.clientID.isEmpty { showSetup = true; error = "Renseignez d'abord l'ID d'application Azure."; return }
        working = true; defer { working = false }
        do { await store.signedIn(accountName: try await signer.signIn()) }
        catch AuthError.cancelled { }
        catch { self.error = error.localizedDescription }
    }
}
