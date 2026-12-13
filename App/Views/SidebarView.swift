import SwiftUI

struct SidebarView: View {
    @EnvironmentObject var store: TaskStore
    @State private var newListName = ""
    @State private var showNewList = false
    @State private var renaming: TodoList?
    @State private var renameText = ""
    #if os(iOS)
    @Binding var showSettings: Bool
    #endif

    var body: some View {
        List(selection: $store.selection) {
            Section {
                smartRow(.all); smartRow(.today); smartRow(.favorites); smartRow(.planned)
            }
            Section("Priorités") {
                smartRow(.p1); smartRow(.p2); smartRow(.p3); smartRow(.triage)
            }
            Section("Mes listes") {
                ForEach(store.lists) { l in
                    Label {
                        HStack { Text(l.name); Spacer(); countBadge(store.count(.list(l.id))) }
                    } icon: {
                        Image(systemName: l.isShared ? "person.2.fill" : "list.bullet").foregroundStyle(Theme.accent)
                    }
                    .tag(Selection.list(l.id))
                    .contextMenu {
                        Button("Renommer", systemImage: "pencil") { renaming = l; renameText = l.name }
                        if !l.isDefault { Button("Supprimer la liste", systemImage: "trash", role: .destructive) { store.delete(l) } }
                    }
                }
                Button { showNewList = true } label: { Label("Nouvelle liste", systemImage: "plus") }
                    .buttonStyle(.plain).foregroundStyle(Theme.accent)
            }
            Section { smartRow(.completed) }
        }
        .navigationTitle("Prio")
        #if os(macOS)
        .navigationSplitViewColumnWidth(min: 210, ideal: 240, max: 320)
        .safeAreaInset(edge: .bottom) { statusBar }
        #else
        .toolbar { ToolbarItem(placement: .topBarTrailing) { Button { showSettings = true } label: { Label("Réglages", systemImage: "gearshape") } } }
        .safeAreaInset(edge: .bottom) { statusBar }
        #endif
        .alert("Nouvelle liste", isPresented: $showNewList) {
            TextField("Nom", text: $newListName)
            Button("Créer") { let n = newListName.trimmingCharacters(in: .whitespaces); if !n.isEmpty { store.createList(name: n) }; newListName = "" }
            Button("Annuler", role: .cancel) { newListName = "" }
        }
        .alert("Renommer la liste", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Nom", text: $renameText)
            Button("Renommer") { if let l = renaming, !renameText.isEmpty { store.rename(l, to: renameText) }; renaming = nil }
            Button("Annuler", role: .cancel) { renaming = nil }
        }
    }

    private func smartRow(_ s: SmartList) -> some View {
        Label {
            HStack { Text(s.title); Spacer(); if s != .completed { countBadge(store.count(.smart(s)), tint: s.color) } }
        } icon: {
            Image(systemName: s.symbol).foregroundStyle(s.color)
        }
        .tag(Selection.smart(s))
    }

    @ViewBuilder private func countBadge(_ n: Int, tint: Color = .secondary) -> some View {
        if n > 0 { Text("\(n)").font(.caption.weight(.semibold).monospacedDigit()).foregroundStyle(tint == .secondary ? Color.secondary : tint) }
    }

    private var statusBar: some View {
        HStack(spacing: 8) {
            Image(systemName: store.mode == .demo ? "sparkles" : "person.crop.circle.fill").foregroundStyle(Theme.accent)
            VStack(alignment: .leading, spacing: 0) {
                Text(store.mode == .demo ? "Mode démo" : (store.accountName ?? "Microsoft To Do")).font(.caption.weight(.semibold)).lineLimit(1)
                Text(store.isLoading ? "Synchronisation…" : (store.lastSync.map { "Sync " + $0.formatted(.relative(presentation: .named)) } ?? "Non synchronisé"))
                    .font(.caption2).foregroundStyle(.secondary)
            }
            Spacer()
            if store.isLoading { ProgressView().controlSize(.small) }
            else { Text("Build \(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?")").font(.caption2.monospacedDigit()).foregroundStyle(.tertiary) }
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(.bar)
    }
}
