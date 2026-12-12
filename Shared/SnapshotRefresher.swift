import Foundation

/// Permet aux widgets (donc à CarPlay) de se mettre à jour sans que l'app soit ouverte :
/// ils lisent Microsoft To Do eux-mêmes et réécrivent l'instantané partagé.
actor SnapshotRefresher {
    static let shared = SnapshotRefresher()
    private var inflight: Task<Void, Never>?

    /// Sans effet en mode démo ou déconnecté. En cas d'échec (hors réseau), l'instantané précédent reste.
    func refresh() async {
        if let inflight { return await inflight.value }      // plusieurs widgets rechargés ensemble
        let task = Task { await Self.fetch() }
        inflight = task
        await task.value
        inflight = nil
    }

    private static func fetch() async {
        guard AppGroup.defaults.string(forKey: "mode") == "microsoft", await TokenManager.shared.isSignedIn,
              Date().timeIntervalSince(SnapshotStore.load().updated) > 30 || SnapshotStore.load().tasks.isEmpty else { return }
        let backend = GraphBackend()
        do {
            let lists = try await backend.fetchLists().filter { !$0.isSystem }
            var tasks: [TodoTask] = []
            for list in lists { tasks += try await backend.fetchTasks(list: list, completed: false) }
            // Déconnexion pendant la lecture : ne pas réécrire des tâches.
            guard AppGroup.defaults.string(forKey: "mode") == "microsoft" else { return }
            SnapshotStore.save(snapshot(lists: lists, tasks: tasks, pending: PendingQueue.all()))
        } catch {
            NSLog("Prio widget : actualisation impossible — \(error.localizedDescription)")
        }
    }

    /// Instantané trié, en tenant compte des actions pas encore envoyées à Microsoft.
    static func snapshot(lists: [TodoList], tasks: [TodoTask], pending: [PendingAction]) -> WidgetSnapshot {
        var open = tasks.filter { !$0.isCompleted }
        for action in pending {
            switch action {
            case .complete(let id, _): open.removeAll { $0.id == id }
            case .patch(let id, _, let field):
                guard let i = open.firstIndex(where: { $0.id == id }) else { continue }
                switch field {
                case .priority(let p): open[i].priority = p.flatMap(Priority.init(rawValue:))
                case .favorite(let f): open[i].isFavorite = f
                case .due(let d): open[i].due = d
                }
            case .create: break
            }
        }
        let names = Dictionary(lists.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
        let items = open.sorted(by: TodoTask.smartOrder).prefix(200).map {
            WidgetTask(id: $0.id, listID: $0.listID, title: $0.title, priority: $0.priority?.rawValue,
                       favorite: $0.isFavorite, due: $0.due, listName: names[$0.listID] ?? "")
        }
        return WidgetSnapshot(updated: Date(), signedIn: true, tasks: Array(items))
    }
}
