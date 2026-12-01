#if os(macOS)
import SwiftUI

struct ServerSettings: View {
    @EnvironmentObject var server: LocalServer
    @State private var showKey = false
    @State private var portText = ""

    var body: some View {
        Form {
            Section {
                Toggle("Activer le serveur web", isOn: $server.enabled)
                LabeledContent("État") {
                    HStack(spacing: 6) {
                        Circle().fill(server.isRunning ? Color.green : Color.secondary).frame(width: 8, height: 8)
                        Text(server.statusText)
                    }
                }
                LabeledContent("Port") {
                    TextField("", text: $portText).frame(width: 80).multilineTextAlignment(.trailing)
                        .onSubmit { if let p = Int(portText), (1024...65535).contains(p) { server.port = p } else { portText = "\(server.port)" } }
                }
            } footer: {
                Text("Le serveur tourne tant que Prio est ouverte (la barre de menus la garde accessible). Il est annoncé par Bonjour (_prio._tcp).")
            }

            if server.enabled {
                Section("Accès sur le réseau local") {
                    ForEach(server.addresses, id: \.self) { ip in
                        LabeledContent("Adresse") { Text("http://\(ip):\(server.port)").textSelection(.enabled).monospaced() }
                    }
                    LabeledContent("Clé d'accès") {
                        HStack {
                            if showKey { Text(server.accessKey).textSelection(.enabled).monospaced().font(.caption) }
                            else { Text("••••••••••••").foregroundStyle(.secondary) }
                            Button(showKey ? "Masquer" : "Afficher") { showKey.toggle() }.buttonStyle(.link)
                        }
                    }
                    HStack {
                        Button("Copier le lien d'accès") {
                            NSPasteboard.general.clearContents(); NSPasteboard.general.setString(server.shareURL, forType: .string)
                        }
                        Button("Nouvelle clé", role: .destructive) { server.regenerateKey() }
                        Spacer()
                        Text("\(server.requestCount) requêtes").font(.caption).foregroundStyle(.secondary)
                    }
                    if server.isRunning, let img = server.qrImage(for: server.shareURL) {
                        HStack {
                            Spacer()
                            VStack(spacing: 6) {
                                Image(nsImage: img).interpolation(.none).resizable().frame(width: 150, height: 150)
                                    .padding(8).background(.white, in: RoundedRectangle(cornerRadius: 12))
                                Text("Scannez pour ouvrir Prio sur un téléphone").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                        }
                    }
                }

                Section {
                    Toggle("Autoriser l'accès depuis Internet", isOn: $server.allowInternet)
                    if server.allowInternet {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Exposez le port **\(server.port)** via un tunnel chiffré — jamais en HTTP clair :").font(.callout)
                            command("tailscale funnel \(server.port)")
                            command("cloudflared tunnel --url http://localhost:\(server.port)")
                            Text("Prio exige la clé d'accès pour toute requête et bloque l'IP après 8 essais ratés. Gardez la clé secrète ; régénérez-la en cas de doute.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                } header: { Text("Internet") } footer: {
                    if !server.allowInternet { Text("Désactivé : seuls les appareils du réseau local (et Tailscale) peuvent se connecter.") }
                }
            }

            Section("API") {
                Text("`GET /api/state` · `POST /api/tasks {\"text\":\"Appeler Paul demain p1 !\"}` · `PATCH /api/tasks/{id}` · `DELETE /api/tasks/{id}`\nEn-tête : `Authorization: Bearer <clé>`")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .onAppear { portText = "\(server.port)" }
    }

    private func command(_ c: String) -> some View {
        HStack {
            Text(c).font(.system(.caption, design: .monospaced)).textSelection(.enabled)
            Spacer()
            Button { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(c, forType: .string) } label: { Image(systemName: "doc.on.doc") }
                .buttonStyle(.borderless)
        }
        .padding(8).background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
    }
}
#endif
