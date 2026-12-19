import SwiftUI

#if os(macOS)
/// Le bouton rouge (fermeture de la fenêtre) quitte l'app, comme on l'attend d'une app à fenêtre unique.
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
#endif

@main
struct PrioApp: App {
    #if os(macOS)
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    #endif
    @StateObject private var store = TaskStore()
    #if os(macOS)
    @StateObject private var server = LocalServer()
    #endif
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        mainWindow
        #if os(macOS)
        Settings {
            SettingsView().environmentObject(store).environmentObject(server)
        }
        MenuBarExtra("Prio", systemImage: "checklist") {
            MenuBarView().environmentObject(store)
        }
        .menuBarExtraStyle(.window)
        #endif
    }

    private var mainWindow: some Scene {
        WindowGroup(id: "main") {
            Group {
                #if os(macOS)
                RootView().environmentObject(server)
                #else
                RootView()
                #endif
            }
            .environmentObject(store)
            .task {
                await store.bootstrap()
                #if os(macOS)
                server.attach(store)
                #endif
            }
            .onChange(of: phase) { _, p in if p == .active { Task { await store.refresh() } } }
            #if os(macOS)
            .frame(minWidth: 960, minHeight: 560)
            .task { // actualisation périodique
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: 90_000_000_000)
                    await store.refresh()
                }
            }
            #endif
        }
        .commands { PrioCommands(store: store) }
    }
}

struct PrioCommands: Commands {
    @ObservedObject var store: TaskStore

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("Nouvelle tâche") { store.focusQuickAdd += 1 }.keyboardShortcut("n")
        }
        CommandMenu("Tâche") {
            let t = store.task(store.selectedTaskID)
            Button("Terminer / rouvrir") { if let t { store.toggleCompleted(t) } }.keyboardShortcut("e").disabled(t == nil)
            Button("Favori") { if let t { store.toggleFavorite(t) } }.keyboardShortcut("d").disabled(t == nil)
            Divider()
            ForEach(Priority.allCases) { p in
                Button("Priorité \(p.label) · \(p.name)") { if let t { store.setPriority(t, p) } }
                    .keyboardShortcut(KeyEquivalent(Character("\(p.rawValue)")), modifiers: .command).disabled(t == nil)
            }
            Divider()
            Button("Aujourd'hui") { if let t { store.setDue(t, Date()) } }.keyboardShortcut("t", modifiers: [.command, .shift]).disabled(t == nil)
            Button("Demain") { if let t { store.setDue(t, Date().adding(days: 1)) } }.disabled(t == nil)
            Divider()
            Button("Supprimer") { if let t { store.delete(t) } }.keyboardShortcut(.delete).disabled(t == nil)
        }
        CommandMenu("Aller à") {
            ForEach(Array([SmartList.today, .favorites, .p1, .p2, .p3, .planned, .all, .triage].enumerated()), id: \.element) { i, s in
                Button(s.title) { store.selection = .smart(s) }.keyboardShortcut(KeyEquivalent(Character("\(i + 1)")), modifiers: [.command, .option])
            }
        }
    }
}
