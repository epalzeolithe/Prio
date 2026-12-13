import SwiftUI

struct TaskGroup: Identifiable {
    var id: String
    var title: String?
    var symbol: String?
    var tint: Color = .secondary
    var tasks: [TodoTask]
}

struct TaskListView: View {
    @EnvironmentObject var store: TaskStore
    @AppStorage("sort") private var sortRaw = TaskSort.smart.rawValue
    @AppStorage("grouping") private var groupingRaw = TaskGrouping.priority.rawValue
    @AppStorage("showCompleted") private var showCompleted = false
    @State private var search = ""
    @State private var filter: Filter = .all
    @Environment(\.boardAvailable) private var boardAvailable
    @AppStorage("board") private var board = false

    enum Filter: Hashable { case all, p(Priority), triage, favorites }

    private var sel: Selection { store.selection ?? .initial }
    private var sort: TaskSort { TaskSort(rawValue: sortRaw) ?? .smart }
    private var grouping: TaskGrouping { TaskGrouping(rawValue: groupingRaw) ?? .none }
    private var isSmartPriority: Bool { if case .smart(let s) = sel { return [.p1, .p2, .p3, .triage].contains(s) }; return false }
    private var isCompletedView: Bool { sel == .smart(.completed) }

    private var title: String {
        switch sel {
        case .smart(let s): return s.title
        case .list(let id): return store.list(id)?.name ?? "Liste"
        }
    }

    // MARK: Données

    private var filtered: [TodoTask] {
        var items = store.tasks(for: sel)
        if case .list = sel, !showCompleted { items.removeAll(where: \.isCompleted) }
        switch filter {
        case .all: break
        case .p(let p): items = items.filter { $0.priority == p }
        case .triage: items = items.filter { $0.priority == nil }
        case .favorites: items = items.filter(\.isFavorite)
        }
        let q = search.trimmingCharacters(in: .whitespaces)
        if !q.isEmpty {
            items = store.tasks.filter { t in
                t.title.localizedCaseInsensitiveContains(q) || t.notes.localizedCaseInsensitiveContains(q)
                    || t.steps.contains { $0.title.localizedCaseInsensitiveContains(q) }
            }
        }
        return items.sorted { TaskStore.sort($0, $1, by: isCompletedView ? .created : sort) }
    }

    private var groups: [TaskGroup] {
        let items = filtered
        var open = items.filter { !$0.isCompleted }
        // Dans « Toutes », les tâches à trier passent en tête quel que soit le groupement, pour pousser à les trier.
        var untriaged: [TodoTask] = []
        if sel == .smart(.all) {
            untriaged = open.filter { $0.priority == nil }
            open.removeAll { $0.priority == nil }
        }
        let done = items.filter(\.isCompleted)
        var out: [TaskGroup]
        let effective = (isSmartPriority || isCompletedView) && grouping == .priority ? .none : grouping
        switch effective {
        case .none: out = open.isEmpty ? [] : [TaskGroup(id: "all", title: untriaged.isEmpty ? nil : "Triées", tasks: open)]
        case .priority:
            out = Priority.allCases.compactMap { p in
                let t = open.filter { $0.priority == p }
                return t.isEmpty ? nil : TaskGroup(id: p.label, title: "\(p.label) · \(p.name)", symbol: "flag.fill", tint: p.color, tasks: t)
            }
            let rest = open.filter { $0.priority == nil }
            if !rest.isEmpty { out.append(TaskGroup(id: "none", title: SmartList.triage.title, symbol: SmartList.triage.symbol, tint: SmartList.triage.color, tasks: rest)) }
        case .due:
            let cal = Calendar.current, today = Date().startOfDay
            func bucket(_ t: TodoTask) -> Int {
                guard let d = t.due else { return 5 }
                if d < today { return 0 }
                if cal.isDateInToday(d) { return 1 }
                if cal.isDateInTomorrow(d) { return 2 }
                if d < today.adding(days: 7) { return 3 }
                return 4
            }
            let meta: [(String, String, Color)] = [("En retard", "exclamationmark.circle.fill", .red), ("Aujourd'hui", "sun.max.fill", .blue),
                                                   ("Demain", "sunrise.fill", .orange), ("Cette semaine", "calendar", .teal),
                                                   ("Plus tard", "calendar.badge.clock", .indigo), ("Sans échéance", "tray", .secondary)]
            out = (0..<6).compactMap { i in
                let t = open.filter { bucket($0) == i }
                return t.isEmpty ? nil : TaskGroup(id: meta[i].0, title: meta[i].0, symbol: meta[i].1, tint: meta[i].2, tasks: t)
            }
        case .list:
            out = store.lists.compactMap { l in
                let t = open.filter { $0.listID == l.id }
                return t.isEmpty ? nil : TaskGroup(id: l.id, title: l.name, symbol: "list.bullet", tint: .purple, tasks: t)
            }
        }
        if !untriaged.isEmpty {
            out.insert(TaskGroup(id: "triage", title: SmartList.triage.title, symbol: SmartList.triage.symbol,
                                 tint: SmartList.triage.color, tasks: untriaged), at: 0)
        }
        if !done.isEmpty { out.append(TaskGroup(id: "done", title: isCompletedView ? nil : "Terminées", symbol: "checkmark.circle", tasks: done)) }
        return out
    }

    private var showsListName: Bool {
        if case .smart = sel { return true }
        return grouping == .list ? false : !search.isEmpty
    }

    // MARK: Vue

    var body: some View {
        let groups = groups
        ScrollViewReader { proxy in
        List(selection: $store.selectedTaskID) {
            ForEach(groups) { g in
                Section {
                    ForEach(g.tasks) { t in
                        TaskRow(task: t, showList: showsListName)
                            .tag(t.id)
                            .contextMenu { TaskActions(task: t) }
                            .swipeActions(edge: .leading, allowsFullSwipe: true) {
                                Button { store.toggleFavorite(t) } label: { Label("Favori", systemImage: "star.fill") }.tint(.yellow)
                                Button { cyclePriority(t) } label: { Label("Priorité", systemImage: "flag.fill") }.tint(t.priority.map { next($0)?.color ?? .gray } ?? Priority.p1.color)
                            }
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) { store.delete(t) } label: { Label("Supprimer", systemImage: "trash") }
                                Button { store.setDue(t, (t.due.map { max($0, Date().startOfDay) } ?? Date().startOfDay).adding(days: 1)) } label: {
                                    Label("Reporter", systemImage: "calendar.badge.plus")
                                }.tint(.blue)
                            }
                            .transition(.asymmetric(insertion: .scale(scale: 0.96).combined(with: .opacity), removal: .opacity))
                    }
                } header: {
                    if let title = g.title {
                        Label { Text(title).textCase(nil) } icon: { if let s = g.symbol { Image(systemName: s).foregroundStyle(g.tint) } }
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(g.id == "done" || g.symbol == nil ? Color.secondary : g.tint)
                    }
                }
            }
            if groups.isEmpty { emptyState.listRowSeparator(.hidden).listRowBackground(Color.clear) }
        }
        .listStyle(.inset)
        #if os(iOS)
        .listStyle(.insetGrouped)
        #endif
        .scrollContentBackground(.hidden)
        .animation(.snappy, value: filtered)
        .navigationTitle(title)
        #if os(iOS)
        // Un grand titre s'étire quand on tire la liste vers le bas et pousse la recherche : titre compact sur iPhone.
        .navigationBarTitleDisplayMode(TopSearch.isPhone ? .inline : .automatic)
        #endif
        .navigationSubtitle(subtitle)
        .modifier(TopSearch(text: $search))
        .safeAreaInset(edge: .top, spacing: 0) {
            VStack(spacing: 0) {
                if TopSearch.isPhone { phoneSearchField }
                if showsFilter { filterBar }
            }
            .background(.bar)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { if !isCompletedView { QuickAddBar() } }
        .toolbar { toolbar }
        .refreshable { await store.refresh() }
        .task(id: sel) { filter = .all; if showCompleted || isCompletedView { await store.loadCompleted(for: sel) } }
        .onChange(of: showCompleted) { _, on in if on { Task { await store.loadCompleted(for: sel) } } }
        .onChange(of: store.selectedTaskID) { _, id in if let id { withAnimation { proxy.scrollTo(id) } } }
        }
    }

    private var subtitle: String {
        let open = filtered.filter { !$0.isCompleted }.count
        let late = filtered.filter(\.isOverdue).count
        if isCompletedView { return "\(filtered.count) terminée\(filtered.count > 1 ? "s" : "")" }
        return "\(open) tâche\(open > 1 ? "s" : "")" + (late > 0 ? " · \(late) en retard" : "")
    }

    private var showsFilter: Bool { !isCompletedView && !isSmartPriority && sel != .smart(.favorites) }

    // MARK: Recherche (iPhone)

    /// Champ fixe en haut : la recherche système d'iOS 26 se déplace et laisse un vide au-dessus de la liste.
    private var phoneSearchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Rechercher dans toutes les tâches", text: $search)
                .textFieldStyle(.plain).submitLabel(.search)
                .autocorrectionDisabled()
            if !search.isEmpty {
                Button { search = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }.buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 9)
        .background(.quaternary.opacity(0.6), in: Capsule())
        .padding(.horizontal, 16).padding(.top, 6).padding(.bottom, 4)
    }

    // MARK: Filtre rapide

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                filterChip("Toutes", .all, tint: Theme.accent)
                ForEach(Priority.allCases) { p in filterChip(p.label, .p(p), tint: p.color) }
                filterChip(SmartList.triage.title, .triage, tint: SmartList.triage.color)
                filterChip("Favoris", .favorites, symbol: "star.fill", tint: Theme.favorite)
            }
            .padding(.horizontal, 16).padding(.vertical, 8)
        }
        .background(.bar)
    }

    private func filterChip(_ label: String, _ value: Filter, symbol: String? = nil, tint: Color) -> some View {
        Button { withAnimation(.snappy) { filter = (filter == value && value != .all) ? .all : value } } label: {
            Chip(text: label, symbol: symbol, tint: tint, filled: filter == value)
        }
        .buttonStyle(.plain)
    }

    // MARK: Barre d'outils

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        if boardAvailable && sel == .smart(.all) {
            ToolbarItem(placement: .primaryAction) {
                Button { board = true } label: { Label("Afficher en colonnes", systemImage: "rectangle.split.3x1") }
            }
        }
        ToolbarItem(placement: .primaryAction) {
            Menu {
                Picker("Trier par", selection: $sortRaw) { ForEach(TaskSort.allCases) { Text($0.label).tag($0.rawValue) } }
                Picker("Grouper par", selection: $groupingRaw) { ForEach(TaskGrouping.allCases) { Text($0.label).tag($0.rawValue) } }
                if case .list = sel { Toggle("Afficher les terminées", isOn: $showCompleted) }
                if isCompletedView, !filtered.isEmpty {
                    Divider()
                    Button("Supprimer les terminées", role: .destructive) { store.clearCompleted(in: nil) }
                }
            } label: { Label("Affichage", systemImage: "line.3.horizontal.decrease.circle") }
        }
        ToolbarItem(placement: .primaryAction) {
            Button { Task { await store.refresh() } } label: {
                if store.isLoading { ProgressView().controlSize(.small) } else { Label("Actualiser", systemImage: "arrow.clockwise") }
            }
            .keyboardShortcut("r", modifiers: .command)
        }
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label(search.isEmpty ? "Rien à faire ici" : "Aucun résultat", systemImage: search.isEmpty ? "checkmark.seal.fill" : "magnifyingglass")
                .symbolRenderingMode(.hierarchical)
        } description: {
            Text(search.isEmpty ? "Ajoutez une tâche ci-dessous, ou profitez du calme." : "Essayez un autre mot-clé.")
        }
        .frame(maxWidth: .infinity).padding(.top, 40)
    }

    // MARK: Priorité par balayage

    private func next(_ p: Priority?) -> Priority? {
        switch p { case nil: return .p1; case .p1?: return .p2; case .p2?: return .p3; case .p3?: return nil }
    }
    private func cyclePriority(_ t: TodoTask) {
        let n = next(t.priority)
        store.mutate(t.id) { $0.priority = n }
    }
}

/// Recherche système (iPad, Mac). Sur iPhone, le champ est intégré à la barre du haut (voir `phoneSearchField`).
private struct TopSearch: ViewModifier {
    @Binding var text: String
    static var isPhone: Bool {
        #if os(iOS)
        UIDevice.current.userInterfaceIdiom == .phone
        #else
        false
        #endif
    }

    func body(content: Content) -> some View {
        if Self.isPhone { content } else { content.searchable(text: $text, prompt: "Rechercher dans toutes les tâches") }
    }
}
