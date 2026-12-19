#if os(macOS)
import SwiftUI

/// Panneau de la barre de menus : tâches prioritaires + saisie rapide.
struct MenuBarView: View {
    @EnvironmentObject var store: TaskStore
    @State private var text = ""
    @Environment(\.openWindow) private var openWindow

    private var top: [TodoTask] {
        store.tasks.filter { !$0.isCompleted && ($0.priority != nil || $0.isFavorite) }
            .sorted { TaskStore.sort($0, $1, by: .smart) }.prefix(9).map { $0 }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                AppLogo(size: 22)
                Text("Prio").font(.headline)
                Spacer()
                Text("\(store.count(.smart(.today))) aujourd'hui").font(.caption).foregroundStyle(.secondary)
            }
            if store.mode == .none {
                Text("Ouvrez Prio pour vous connecter.").font(.callout).foregroundStyle(.secondary)
            } else if top.isEmpty {
                Text("Aucune tâche prioritaire ✨").font(.callout).foregroundStyle(.secondary).padding(.vertical, 8)
            } else {
                VStack(spacing: 2) {
                    ForEach(top) { t in
                        HStack(spacing: 8) {
                            Button { withAnimation { store.toggleCompleted(t) } } label: {
                                CheckCircle(done: t.isCompleted, tint: t.priority.map(\.color) ?? Theme.accent, size: 18)
                            }.buttonStyle(.plain)
                            if let p = t.priority { PriorityBadge(priority: p, compact: true) }
                            Text(t.title).lineLimit(1).font(.callout)
                            Spacer(minLength: 0)
                            if t.isFavorite { Image(systemName: "star.fill").font(.caption).foregroundStyle(Theme.favorite) }
                        }
                        .padding(.vertical, 3)
                    }
                }
            }
            Divider()
            HStack {
                Image(systemName: "plus.circle.fill").foregroundStyle(Theme.gradient)
                TextField("Nouvelle tâche…", text: $text).textFieldStyle(.plain).onSubmit {
                    let t = text.trimmingCharacters(in: .whitespaces)
                    if !t.isEmpty { store.add(text: t); text = "" }
                }
            }
            HStack {
                Button("Ouvrir Prio") {
                    NSApp.activate(ignoringOtherApps: true)
                    if let w = NSApp.windows.first(where: { $0.canBecomeMain }) { w.makeKeyAndOrderFront(nil) } else { openWindow(id: "main") }
                }
                Spacer()
                Button("Quitter") { NSApp.terminate(nil) }
            }
            .buttonStyle(.link).font(.caption)
        }
        .padding(14)
        .frame(width: 340)
    }
}
#endif
