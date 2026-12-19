import SwiftUI
import WidgetKit

enum AccountMode: String { case none, demo, microsoft }

@MainActor
final class TaskStore: ObservableObject {
    // MARK: État publié
    @Published private(set) var lists: [TodoList] = []
    @Published private(set) var tasks: [TodoTask] = []
    @Published var mode: AccountMode = .none
    @Published var accountName: String?
    @Published var isLoading = false
    @Published var lastSync: Date?
    @Published var banner: String?

    @Published var selection: Selection? = .initial
    @Published var selectedTaskID: String?
    @Published var editingTitleID: String?    // tâche dont le titre est en cours d'édition dans la liste
    @Published var focusQuickAdd = 0          // incrémenté pour demander le focus

    private var backend: TodoBackend?
    private var chain: Task<Void, Never>?
    private var idMap: [String: String] = [:]   // id local → id serveur
    private var loadedCompleted: Set<String> = []

    // MARK: Cache disque
    private struct Cache: Codable { var lists: [TodoList]; var tasks: [TodoTask]; var accountName: String? }
    private var cacheURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Prio")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("cache-\(mode.rawValue).json")
    }

    // MARK: - Démarrage

    func bootstrap() async {
        if let raw = AppGroup.defaults.string(forKey: "mode"), let m = AccountMode(rawValue: raw) { mode = m }
        if mode == .microsoft, !(await TokenManager.shared.isSignedIn) { mode = .none }
        configureBackend()
        loadCache()
        publishSnapshot()
        await refresh()
    }

    private func configureBackend() {
        switch mode {
        case .none: backend = nil
        case .demo: backend = DemoBackend()
        case .microsoft: backend = GraphBackend()
        }
        AppGroup.defaults.set(mode.rawValue, forKey: "mode")
    }

    private func loadCache() {
        guard mode != .none, let d = try? Data(contentsOf: cacheURL) else { return }
        let dec = JSONDecoder(); dec.dateDecodingStrategy = .iso8601
        if let c = try? dec.decode(Cache.self, from: d) {
            lists = c.lists; tasks = c.tasks; accountName = c.accountName
        }
    }

    private func saveCache() {
        guard mode != .none else { return }
        let enc = JSONEncoder(); enc.dateEncodingStrategy = .iso8601
        if let d = try? enc.encode(Cache(lists: lists, tasks: tasks, accountName: accountName)) { try? d.write(to: cacheURL, options: .atomic) }
    }

    // MARK: - Connexion

    func useDemo() async {
        mode = .demo
        resetData()
        configureBackend()
        selection = .initial
        await refresh()
    }

    func signedIn(accountName: String?) async {
        mode = .microsoft
        resetData()
        self.accountName = accountName
        configureBackend()
        selection = .initial
        await refresh()
    }

    func signOut() async {
        await TokenManager.shared.signOut()
        try? FileManager.default.removeItem(at: cacheURL)
        mode = .none
        resetData()
        configureBackend()
        publishSnapshot()
    }

    private func resetData() {
        lists = []; tasks = []; accountName = nil; loadedCompleted = []; selectedTaskID = nil; idMap = [:]
    }

    func resetDemo() async {
        guard mode == .demo else { return }
        (backend as? DemoBackend)?.reset()
        loadedCompleted = []
        await refresh()
    }

    // MARK: - Synchronisation

    func refresh() async {
        guard let backend else { return }
        await chain?.value                 // laisse finir les envois en cours
        await drainPending()
        isLoading = true
        defer { isLoading = false }
        do {
            let fetchedLists = try await backend.fetchLists().filter { !$0.isSystem }
            var fetched: [TodoTask] = []
            try await withThrowingTaskGroup(of: [TodoTask].self) { group in
                for l in fetchedLists { group.addTask { try await backend.fetchTasks(list: l, completed: false) } }
                for try await part in group { fetched += part }
            }
            let ids = Set(fetchedLists.map(\.id))
            let keptCompleted = tasks.filter { $0.isCompleted && ids.contains($0.listID) && loadedCompleted.contains($0.listID) }
            let locals = tasks.filter { $0.isLocalOnly }
            lists = fetchedLists
            tasks = fetched + keptCompleted + locals
            lastSync = Date()
            if case .list(let id)? = selection, !ids.contains(id) { selection = .initial }
            for l in fetchedLists where loadedCompleted.contains(l.id) { await loadCompleted(listID: l.id, force: true) }
            saveCache(); publishSnapshot()
        } catch {
            report(error)
        }
    }

    /// Charge les tâches terminées d'une liste (ou de toutes) à la demande.
    func loadCompleted(for selection: Selection?) async {
        switch selection {
        case .list(let id)?: await loadCompleted(listID: id)
        case .smart(.completed)?: for l in lists { await loadCompleted(listID: l.id) }
        default: break
        }
    }

    private func loadCompleted(listID: String, force: Bool = false) async {
        guard let backend, let list = lists.first(where: { $0.id == listID }), force || !loadedCompleted.contains(listID) else { return }
        do {
            let done = try await backend.fetchTasks(list: list, completed: true)
            tasks.removeAll { $0.listID == listID && $0.isCompleted }
            tasks += done
            loadedCompleted.insert(listID)
            saveCache()
        } catch { report(error) }
    }

    func loadSteps(for task: TodoTask) async {
        guard let backend, !task.isLocalOnly, let steps = try? await backend.fetchSteps(task: task),
              let i = tasks.firstIndex(where: { $0.id == task.id }), tasks[i].steps != steps else { return }
        tasks[i].steps = steps
    }

    /// Rejoue les actions déclenchées depuis un widget ou Siri.
    func drainPending() async {
        for action in PendingQueue.all() {
            switch action {
            case .complete(let id, _):
                if let t = tasks.first(where: { $0.id == id }), !t.isCompleted { setCompleted(t, true) }
            case .create(let text):
                if lists.isEmpty { continue }      // gardée pour la prochaine actualisation
                add(text: text)
            case .patch(let id, _, let field):
                mutate(id) {
                    switch field {
                    case .priority(let p): $0.priority = p.flatMap(Priority.init(rawValue:))
                    case .favorite(let f): $0.isFavorite = f
                    case .due(let d): $0.due = d
                    }
                }
            }
            PendingQueue.remove(action)
        }
    }

    // MARK: - Lecture

    func task(_ id: String?) -> TodoTask? { id.flatMap { id in tasks.first { $0.id == id } } }
    func list(_ id: String) -> TodoList? { lists.first { $0.id == id } }
    var defaultList: TodoList? { lists.first(where: \.isDefault) ?? lists.first }

    func tasks(for sel: Selection) -> [TodoTask] {
        let endOfToday = Date().startOfDay.adding(days: 1)
        switch sel {
        case .list(let id): return tasks.filter { $0.listID == id }
        case .smart(let s):
            switch s {
            case .today: return tasks.filter { !$0.isCompleted && ($0.due.map { $0 < endOfToday } ?? false) }
            case .planned: return tasks.filter { !$0.isCompleted && $0.due != nil }
            case .favorites: return tasks.filter { !$0.isCompleted && $0.isFavorite }
            case .p1: return tasks.filter { !$0.isCompleted && $0.priority == .p1 }
            case .p2: return tasks.filter { !$0.isCompleted && $0.priority == .p2 }
            case .p3: return tasks.filter { !$0.isCompleted && $0.priority == .p3 }
            case .triage: return tasks.filter { !$0.isCompleted && $0.priority == nil }
            case .all: return tasks.filter { !$0.isCompleted }
            case .completed: return tasks.filter(\.isCompleted)
            }
        }
    }

    func count(_ sel: Selection) -> Int {
        switch sel {
        case .smart(.completed): return 0
        default: return tasks(for: sel).filter { !$0.isCompleted }.count
        }
    }

    var overdueCount: Int { tasks.filter(\.isOverdue).count }

    static func sort(_ a: TodoTask, _ b: TodoTask, by mode: TaskSort) -> Bool {
        func smart() -> Bool { TodoTask.smartOrder(a, b) }
        switch mode {
        case .smart: return smart()
        case .due:
            switch (a.due, b.due) {
            case let (x?, y?) where x != y: return x < y
            case (_?, nil): return true
            case (nil, _?): return false
            default: return smart()
            }
        case .priority:
            let pa = a.priority?.rawValue ?? 9, pb = b.priority?.rawValue ?? 9
            return pa != pb ? pa < pb : smart()
        case .title: return a.title.localizedCaseInsensitiveCompare(b.title) == .orderedAscending
        case .created: return (a.createdAt ?? .distantPast) > (b.createdAt ?? .distantPast)
        }
    }

    /// Ouvre l'app sur une tâche (touchée dans un widget) : vue « Toutes » et tâche sélectionnée.
    func open(taskID: String) {
        Task {
            // Au lancement à froid, le cache n'est pas encore chargé.
            for _ in 0..<20 where task(taskID) == nil { try? await Task.sleep(for: .milliseconds(250)) }
            guard task(taskID) != nil else { return }
            selection = .smart(.all)
            // Le changement de vue efface la sélection : on la pose ensuite.
            try? await Task.sleep(for: .milliseconds(300))
            selectedTaskID = taskID
        }
    }

    // MARK: - Écriture (optimiste)

    /// Ajoute une tâche depuis une phrase de saisie rapide.
    @discardableResult
    func add(text: String, listID: String? = nil, priority: Priority? = nil, favorite: Bool = false) -> TodoTask? {
        var fallback = listID
        if fallback == nil, case .list(let id)? = selection { fallback = id }
        guard var t = QuickAddParser.makeTask(from: text, lists: lists, defaultListID: fallback) else { return nil }
        if t.priority == nil { t.priority = priority }
        if favorite { t.isFavorite = true }
        // Dans la vue "Aujourd'hui" ou une priorité, la nouvelle tâche hérite du contexte.
        if case .smart(let s)? = selection, listID == nil {
            if s == .today, t.due == nil { t.due = Date().startOfDay }
            if s == .favorites { t.isFavorite = true }
            if t.priority == nil { t.priority = [.p1: Priority.p1, .p2: .p2, .p3: .p3][s] }
        }
        return insert(t)
    }

    @discardableResult
    func insert(_ task: TodoTask) -> TodoTask {
        var t = task
        t.createdAt = Date(); t.modifiedAt = Date()
        tasks.append(t)
        let localID = t.id
        enqueue { [self] in
            guard let backend else { return }
            do {
                var toCreate = tasks.first { $0.id == localID } ?? t
                toCreate.id = localID
                let created = try await backend.create(toCreate)
                idMap[localID] = created.id
                if let i = tasks.firstIndex(where: { $0.id == localID }) {
                    let hadSteps = tasks[i].steps.count == created.steps.count
                    tasks[i].id = created.id
                    if hadSteps { tasks[i].steps = created.steps }
                }
                if selectedTaskID == localID { selectedTaskID = created.id }
                saveCache(); publishSnapshot()
            } catch { fail(error) }
        }
        publishSnapshot()
        return t
    }

    func update(_ new: TodoTask) {
        guard let i = tasks.firstIndex(where: { $0.id == new.id }) else { return }
        let old = tasks[i]
        guard old != new else { return }
        var n = new; n.modifiedAt = Date()
        tasks[i] = n
        saveCache(); publishSnapshot()
        if old.listID != n.listID { return moveRemote(old: old, new: n) }
        let hadLocalID = old.isLocalOnly
        enqueue { [self] in
            guard let backend else { return }
            // Une tâche encore locale sera créée par l'envoi précédent : on reprend les données courantes.
            let realID = idMap[n.id] ?? n.id
            if hadLocalID && realID == n.id { return }          // création échouée
            var o = old, nn = n
            o.id = realID; nn.id = realID
            do {
                let res = try await backend.update(old: o, new: nn)
                if let j = tasks.firstIndex(where: { $0.id == realID }) {
                    if tasks[j].steps.count == res.steps.count, tasks[j].steps != res.steps { tasks[j].steps = res.steps }
                }
                if n.isCompleted && !old.isCompleted && n.recurrence != nil { await refreshSoon() }
                saveCache()
            } catch { fail(error) }
        }
    }

    func mutate(_ id: String, _ change: (inout TodoTask) -> Void) {
        guard var t = task(id) else { return }
        change(&t)
        update(t)
    }

    func setCompleted(_ t: TodoTask, _ done: Bool) {
        mutate(t.id) {
            $0.isCompleted = done
            $0.completedAt = done ? Date() : nil
        }
    }
    func toggleCompleted(_ t: TodoTask) { setCompleted(t, !t.isCompleted) }
    func toggleFavorite(_ t: TodoTask) { mutate(t.id) { $0.isFavorite.toggle() } }
    func setPriority(_ t: TodoTask, _ p: Priority?) { mutate(t.id) { $0.priority = ($0.priority == p) ? nil : p } }
    func setDue(_ t: TodoTask, _ d: Date?) { mutate(t.id) { $0.due = d?.startOfDay } }

    func delete(_ t: TodoTask) {
        tasks.removeAll { $0.id == t.id }
        if selectedTaskID == t.id { selectedTaskID = nil }
        saveCache(); publishSnapshot()
        enqueue { [self] in
            guard let backend else { return }
            var x = t
            x.id = idMap[t.id] ?? t.id
            if x.isLocalOnly { return }
            do { try await backend.delete(x) } catch { fail(error) }
        }
    }

    func clearCompleted(in listID: String?) {
        for t in tasks where t.isCompleted && (listID == nil || t.listID == listID) { delete(t) }
    }

    private func moveRemote(old: TodoTask, new: TodoTask) {
        enqueue { [self] in
            guard let backend else { return }
            var o = old; o.id = idMap[old.id] ?? old.id
            var n = new; n.id = o.id
            do {
                var copy = n; copy.id = "local-move"
                let created = try await backend.create(copy)
                if !o.isLocalOnly { try await backend.delete(o) }
                idMap[new.id] = created.id
                if let i = tasks.firstIndex(where: { $0.id == new.id }) { tasks[i].id = created.id; tasks[i].steps = created.steps }
                if selectedTaskID == new.id { selectedTaskID = created.id }
                saveCache()
            } catch { fail(error) }
        }
    }

    // MARK: Étapes

    func addStep(_ title: String, to taskID: String) {
        mutate(taskID) { $0.steps.append(TodoStep(id: "local-" + UUID().uuidString, title: title)) }
    }

    // MARK: Listes

    func createList(name: String) {
        let tmp = TodoList(id: "local-" + UUID().uuidString, name: name)
        lists.append(tmp)
        selection = .list(tmp.id)
        enqueue { [self] in
            guard let backend else { return }
            do {
                let real = try await backend.createList(name: name)
                if let i = lists.firstIndex(where: { $0.id == tmp.id }) { lists[i] = real }
                for i in tasks.indices where tasks[i].listID == tmp.id { tasks[i].listID = real.id }
                if selection == .list(tmp.id) { selection = .list(real.id) }
                saveCache()
            } catch { fail(error) }
        }
    }

    func rename(_ list: TodoList, to name: String) {
        guard let i = lists.firstIndex(where: { $0.id == list.id }) else { return }
        lists[i].name = name
        enqueue { [self] in
            guard let backend else { return }
            do { try await backend.renameList(list, to: name); saveCache() } catch { fail(error) }
        }
    }

    func delete(_ list: TodoList) {
        lists.removeAll { $0.id == list.id }
        tasks.removeAll { $0.listID == list.id }
        if selection == .list(list.id) { selection = .initial }
        saveCache(); publishSnapshot()
        enqueue { [self] in
            guard let backend else { return }
            do { try await backend.deleteList(list) } catch { fail(error) }
        }
    }

    /// Attend la fin des envois en cours (utilisé par le serveur pour renvoyer des identifiants définitifs).
    func waitForSync() async { await chain?.value }
    func resolvedID(_ id: String) -> String { idMap[id] ?? id }

    // MARK: - Utilitaires internes

    private func enqueue(_ work: @escaping @MainActor () async -> Void) {
        let previous = chain
        chain = Task { @MainActor in
            await previous?.value
            await work()
        }
    }

    private func refreshSoon() async {
        try? await Task.sleep(nanoseconds: 1_200_000_000)
        await refresh()
    }

    private func fail(_ error: Error) {
        report(error)
        Task { await refresh() }       // revient à l'état du serveur
    }

    func report(_ error: Error) {
        let msg = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        banner = (error as? URLError)?.code == .notConnectedToInternet ? "Hors connexion — modifications non envoyées." : msg
        Task {
            try? await Task.sleep(nanoseconds: 6_000_000_000)
            banner = nil
        }
    }

    // MARK: - Widgets

    func publishSnapshot() {
        let names = Dictionary(uniqueKeysWithValues: lists.map { ($0.id, $0.name) })
        let items = tasks
            .filter { !$0.isCompleted && !$0.isLocalOnly }
            .sorted { Self.sort($0, $1, by: .smart) }
            .prefix(200)
            .map { WidgetTask(id: $0.id, listID: $0.listID, title: $0.title, priority: $0.priority?.rawValue,
                              favorite: $0.isFavorite, due: $0.due, listName: names[$0.listID] ?? "") }
        SnapshotStore.save(WidgetSnapshot(updated: Date(), signedIn: mode != .none, tasks: Array(items)))
        WidgetCenter.shared.reloadAllTimelines()
        PrioShortcuts.updateAppShortcutParameters()
    }
}
