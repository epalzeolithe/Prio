import Foundation
import AppIntents
import WidgetKit

/// Actions exécutables hors de l'app (widget, Siri, CarPlay) : directes si possible, sinon mises en file.
enum QuickActions {
    private static var isMicrosoft: Bool { AppGroup.defaults.string(forKey: "mode") == "microsoft" }

    static func complete(taskID: String, listID: String) async {
        var snap = SnapshotStore.load()
        snap.tasks.removeAll { $0.id == taskID }
        SnapshotStore.save(snap)
        WidgetCenter.shared.reloadAllTimelines()
        if isMicrosoft, await TokenManager.shared.isSignedIn {
            var old = TodoTask(id: taskID, listID: listID, title: "")
            var new = old; new.isCompleted = true; old.isCompleted = false
            if (try? await GraphBackend().update(old: old, new: new)) != nil { return }
        }
        PendingQueue.append(.complete(taskID: taskID, listID: listID))
    }

    /// Modifie priorité / favori / échéance. Renvoie true si c'est déjà synchronisé avec Microsoft.
    @discardableResult
    static func patch(taskID: String, listID: String, field: TaskPatch) async -> Bool {
        var snap = SnapshotStore.load()
        guard let i = snap.tasks.firstIndex(where: { $0.id == taskID }) else {
            PendingQueue.append(.patch(taskID: taskID, listID: listID, field: field)); return false
        }
        let before = snap.tasks[i]
        switch field {
        case .priority(let p): snap.tasks[i].priority = p
        case .favorite(let f): snap.tasks[i].favorite = f
        case .due(let d): snap.tasks[i].due = d
        }
        SnapshotStore.save(snap)
        WidgetCenter.shared.reloadAllTimelines()
        if isMicrosoft, await TokenManager.shared.isSignedIn {
            var old = TodoTask(id: taskID, listID: listID, title: before.title)
            old.priority = before.priorityValue; old.isFavorite = before.favorite; old.due = before.due
            var new = old
            switch field {
            case .priority(let p): new.priority = p.flatMap(Priority.init(rawValue:))
            case .favorite(let f): new.isFavorite = f
            case .due(let d): new.due = d
            }
            if (try? await GraphBackend().update(old: old, new: new)) != nil { return true }
        }
        PendingQueue.append(.patch(taskID: taskID, listID: listID, field: field))
        return false
    }

    /// Renvoie true si la tâche a été créée tout de suite.
    @discardableResult
    static func add(text: String) async -> Bool {
        if isMicrosoft, await TokenManager.shared.isSignedIn {
            let backend = GraphBackend()
            if let lists = try? await backend.fetchLists().filter({ !$0.isSystem }),
               let task = QuickAddParser.makeTask(from: text, lists: lists, defaultListID: nil),
               let created = try? await backend.create(task) {
                var snap = SnapshotStore.load()
                snap.tasks.append(WidgetTask(id: created.id, listID: created.listID, title: created.title,
                                             priority: created.priority?.rawValue, favorite: created.isFavorite,
                                             due: created.due, listName: lists.first { $0.id == created.listID }?.name ?? ""))
                SnapshotStore.save(snap)
                WidgetCenter.shared.reloadAllTimelines()
                return true
            }
        }
        PendingQueue.append(.create(text: text))
        return false
    }
}

/// Termine une tâche depuis un widget.
struct CompleteTaskIntent: AppIntent {
    static var title: LocalizedStringResource = "Terminer la tâche"
    static var isDiscoverable: Bool { false }

    @Parameter(title: "Identifiant") var taskID: String
    @Parameter(title: "Liste") var listID: String

    init() {}
    init(taskID: String, listID: String) { self.taskID = taskID; self.listID = listID }

    func perform() async throws -> some IntentResult {
        await QuickActions.complete(taskID: taskID, listID: listID)
        return .result()
    }
}
