import SwiftUI

extension EnvironmentValues {
    /// Vrai quand l'écran permet le tableau en colonnes (Mac, iPad en paysage).
    @Entry var boardAvailable = false
}

/// Toutes les tâches ouvertes en colonnes (3 ou 4, selon qu'il reste des tâches à trier) ; glisser une carte d'une colonne à l'autre change sa priorité.
struct BoardView: View {
    @EnvironmentObject var store: TaskStore
    @AppStorage("board") private var board = false
    @AppStorage("sort") private var sortRaw = TaskSort.smart.rawValue
    @State private var targeted: Int?

    /// « À trier » en tête, comme dans la liste « Toutes » ; la colonne disparaît quand tout est trié.
    private var columns: [Priority?] {
        store.tasks(for: .smart(.triage)).isEmpty ? [.p1, .p2, .p3] : [nil, .p1, .p2, .p3]
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            ForEach(columns, id: \.self) { column($0) }
        }
        .padding(.horizontal, 12).padding(.top, 8)
        .animation(.snappy, value: columns)
        .safeAreaInset(edge: .bottom, spacing: 0) { QuickAddBar() }
        .navigationTitle(SmartList.all.title)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { board = false } label: { Label("Afficher en liste", systemImage: "list.bullet") }
            }
            ToolbarItem(placement: .primaryAction) {
                Button { Task { await store.refresh() } } label: {
                    if store.isLoading { ProgressView().controlSize(.small) } else { Label("Actualiser", systemImage: "arrow.clockwise") }
                }
                .keyboardShortcut("r", modifiers: .command)
            }
        }
        .sheet(isPresented: Binding(get: { store.selectedTaskID != nil }, set: { if !$0 { store.selectedTaskID = nil } })) {
            NavigationStack {
                if let id = store.selectedTaskID {
                    TaskDetailView(taskID: id)
                        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("OK") { store.selectedTaskID = nil } } }
                }
            }
            #if os(macOS)
            .frame(minWidth: 440, minHeight: 560)
            #endif
        }
    }

    private func column(_ p: Priority?) -> some View {
        let sort = TaskSort(rawValue: sortRaw) ?? .smart
        let tasks = store.tasks(for: .smart(.all)).filter { $0.priority == p }.sorted { TaskStore.sort($0, $1, by: sort) }
        let tint = p?.color ?? SmartList.triage.color
        let key = p?.rawValue ?? 0
        return VStack(spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: p == nil ? SmartList.triage.symbol : "flag.fill")
                Text(p.map { "\($0.label) · \($0.name)" } ?? SmartList.triage.title).lineLimit(1)
                Spacer(minLength: 0)
                Text("\(tasks.count)").monospacedDigit()
            }
            .font(.headline).foregroundStyle(tint)
            .padding(12)
            ScrollView {
                LazyVStack(spacing: 8) { ForEach(tasks) { card($0, tint: tint) } }
                    .padding([.horizontal, .bottom], 8)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(tint.opacity(targeted == key ? 0.22 : 0.08), in: RoundedRectangle(cornerRadius: 16))
        .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(tint.opacity(targeted == key ? 0.9 : 0), lineWidth: 2) }
        .contentShape(Rectangle())          // toute la colonne accepte le dépôt, même vide
        .dropDestination(for: String.self) { ids, _ in
            let moved = ids.compactMap { store.task($0) }.filter { $0.priority != p }
            withAnimation(.snappy) { for t in moved { store.mutate(t.id) { $0.priority = p } } }
            return !moved.isEmpty
        } isTargeted: { on in
            if on { targeted = key } else if targeted == key { targeted = nil }
        }
    }

    private func card(_ t: TodoTask, tint: Color) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Button { withAnimation(.snappy) { store.toggleCompleted(t) } } label: { CheckCircle(done: t.isCompleted, tint: tint) }
                .buttonStyle(.plain)
            VStack(alignment: .leading, spacing: 4) {
                InlineTitle(task: t, font: .callout)
                if let d = t.due {
                    Text(Theme.dueText(d)).font(.caption).foregroundStyle(t.isOverdue ? Color.red : Color.secondary)
                }
            }
            Spacer(minLength: 0)
            if t.isFavorite { Image(systemName: "star.fill").font(.caption).foregroundStyle(Theme.favorite) }
        }
        .padding(10)
        .background(.background, in: RoundedRectangle(cornerRadius: 12))
        .contentShape(.dragPreview, RoundedRectangle(cornerRadius: 12))
        .onTapGesture(count: 2) { store.editingTitleID = t.id }
        .contextMenu {
            Button { store.selectedTaskID = t.id } label: { Label("Détails…", systemImage: "info.circle") }
            TaskActions(task: t)
        }
        .draggable(t.id)
    }
}
