import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var store: TaskStore
    #if os(macOS)
    @EnvironmentObject var server: LocalServer
    #endif

    var body: some View {
        #if os(macOS)
        TabView {
            GeneralSettings().tabItem { Label("Général", systemImage: "gearshape") }
            ServerSettings().tabItem { Label("Serveur", systemImage: "network") }
            HelpSettings().tabItem { Label("Widgets & CarPlay", systemImage: "carplay") }
        }
        .frame(width: 560, height: 560)
        #else
        Form {
            GeneralSettings()
            HelpSettings()
        }
        .navigationTitle("Réglages")
        #endif
    }
}

struct GeneralSettings: View {
    @EnvironmentObject var store: TaskStore
    @AppStorage("sort") private var sort = TaskSort.smart.rawValue
    @AppStorage("grouping") private var grouping = TaskGrouping.priority.rawValue
    @AppStorage("showCompleted") private var showCompleted = false
    @State private var clientID = AuthConfig.clientID
    @State private var working = false
    @State private var error: String?
    private let signer = WebSignIn()

    var body: some View {
        Form {
            Section("Compte") {
                switch store.mode {
                case .demo:
                    LabeledContent("Mode", value: "Démonstration")
                    Button("Réinitialiser les données de démo") { Task { await store.resetDemo() } }
                case .microsoft:
                    LabeledContent("Connecté", value: store.accountName ?? "Microsoft")
                case .none: EmptyView()
                }
                if store.mode != .microsoft {
                    TextField("ID d'application Azure", text: $clientID)
                        .autocorrectionDisabled()
                        .onChange(of: clientID) { _, v in AuthConfig.clientID = v }
                    Button { Task { await connect() } } label: { if working { ProgressView().controlSize(.small) } else { Text("Se connecter à Microsoft") } }
                        .disabled(working || clientID.isEmpty)
                }
                if store.mode != .none {
                    Button(store.mode == .demo ? "Quitter la démo" : "Se déconnecter", role: .destructive) { Task { await store.signOut() } }
                }
                if let error { Text(error).font(.caption).foregroundStyle(.red) }
            }
            Section("Affichage") {
                Picker("Tri par défaut", selection: $sort) { ForEach(TaskSort.allCases) { Text($0.label).tag($0.rawValue) } }
                Picker("Groupement", selection: $grouping) { ForEach(TaskGrouping.allCases) { Text($0.label).tag($0.rawValue) } }
                Toggle("Afficher les tâches terminées dans les listes", isOn: $showCompleted)
            }
            Section("À propos") {
                LabeledContent("Version", value: Self.versionText)
                if let d = Self.buildDate { LabeledContent("Compilée le", value: d.formatted(date: .abbreviated, time: .shortened)) }
            }
            Section("Priorités") {
                Text("Une priorité est écrite au début du titre : **P1**, **P2** ou **P3**. Elle reste donc visible dans Microsoft To Do (web, iOS, Android, Windows). Le favori correspond à l'étoile « Importante ».")
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private static var versionText: String {
        let i = Bundle.main.infoDictionary
        return "\(i?["CFBundleShortVersionString"] as? String ?? "1.0") (\(i?["CFBundleVersion"] as? String ?? "1"))"
    }
    private static var buildDate: Date? {
        (Bundle.main.object(forInfoDictionaryKey: "PrioBuildDate") as? String).flatMap { ISO8601DateFormatter().date(from: $0) }
    }

    private func connect() async {
        error = nil; working = true; defer { working = false }
        do { await store.signedIn(accountName: try await signer.signIn()) }
        catch AuthError.cancelled { }
        catch { self.error = error.localizedDescription }
    }
}

struct HelpSettings: View {
    var body: some View {
        Form {
            Section("Widgets") {
                row("square.grid.2x2", "Ajoutez les widgets « Favoris » et « Priorités » à l'écran d'accueil, au Centre de notifications (Mac) ou à l'écran verrouillé.")
                row("checkmark.circle", "Touchez le rond d'une tâche dans un widget pour la terminer, sans ouvrir l'app.")
            }
            Section("CarPlay") {
                row("carplay", "Les widgets de taille S s'affichent dans le tableau de bord CarPlay : ajoutez-y « Favoris » ou « Priorités » (iOS › CarPlay › Personnaliser).")
                row("mic.fill", "Dites « Dis Siri, ajoute une tâche dans Prio » : la phrase est analysée (« …demain 15h p1 ! »).")
                row("speaker.wave.2.fill", "« Dis Siri, mes priorités dans Prio » lit vos tâches P1 et favoris.")
            }
        }
        .formStyle(.grouped)
    }
    private func row(_ symbol: String, _ text: String) -> some View {
        Label { Text(text).font(.callout) } icon: { Image(systemName: symbol).foregroundStyle(Theme.accent) }
    }
}
