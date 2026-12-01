import Foundation

// MARK: - Conteneur partagé app ⇄ widgets

enum AppGroup {
    static let id = "group.com.arnaudcapdepon.Prio"

    /// Dossier partagé avec les widgets ; repli sur Application Support si le groupe n'est pas disponible.
    static let containerURL: URL = {
        if let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id) {
            return url
        }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Prio", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base
    }()

    static let defaults: UserDefaults = UserDefaults(suiteName: id) ?? .standard
}

// MARK: - Instantané pour les widgets

struct WidgetTask: Codable, Identifiable, Hashable {
    var id: String
    var listID: String
    var title: String
    var priority: Int?
    var favorite: Bool
    var due: Date?
    var listName: String

    var priorityValue: Priority? { priority.flatMap(Priority.init(rawValue:)) }
    var isOverdue: Bool { due.map { $0 < Date().startOfDay } ?? false }
}

struct WidgetSnapshot: Codable {
    var updated: Date = Date()
    var signedIn: Bool = false
    var tasks: [WidgetTask] = []

    static let sample = WidgetSnapshot(signedIn: true, tasks: [
        WidgetTask(id: "1", listID: "l", title: "Appeler le garage", priority: 1, favorite: true, due: Date(), listName: "Perso"),
        WidgetTask(id: "2", listID: "l", title: "Envoyer la facture", priority: 1, favorite: false, due: Date().adding(days: -1), listName: "Travail"),
        WidgetTask(id: "3", listID: "l", title: "Réserver le restaurant", priority: 2, favorite: true, due: Date().adding(days: 1), listName: "Perso"),
        WidgetTask(id: "4", listID: "l", title: "Acheter du café", priority: 3, favorite: false, due: nil, listName: "Courses"),
        WidgetTask(id: "5", listID: "l", title: "Relire le contrat", priority: nil, favorite: true, due: nil, listName: "Travail"),
    ])
}

enum SnapshotStore {
    private static var url: URL { AppGroup.containerURL.appendingPathComponent("snapshot.json") }

    static func save(_ snapshot: WidgetSnapshot) {
        let enc = JSONEncoder(); enc.dateEncodingStrategy = .iso8601
        do { try enc.encode(snapshot).write(to: url, options: .atomic) }
        catch { NSLog("Prio snapshot: \(error) @ \(url.path)") }
    }

    static func load() -> WidgetSnapshot {
        let dec = JSONDecoder(); dec.dateDecodingStrategy = .iso8601
        guard let data = try? Data(contentsOf: url), let s = try? dec.decode(WidgetSnapshot.self, from: data) else {
            return WidgetSnapshot()
        }
        return s
    }
}

// MARK: - File d'actions en attente (widgets, Siri, CarPlay)

/// Actions déclenchées hors de l'app (widget, Siri) : exécutées tout de suite si possible,
/// sinon rejouées par l'app au prochain passage au premier plan.
enum PendingAction: Codable, Equatable {
    case complete(taskID: String, listID: String)
    case create(text: String)
    case patch(taskID: String, listID: String, field: TaskPatch)
}

/// Modification simple d'une tâche, demandée hors de l'app (Siri).
enum TaskPatch: Codable, Equatable {
    case priority(Int?)
    case favorite(Bool)
    case due(Date?)
}

enum PendingQueue {
    private static var url: URL { AppGroup.containerURL.appendingPathComponent("pending.json") }
    private static let lock = NSLock()

    static func all() -> [PendingAction] {
        lock.lock(); defer { lock.unlock() }
        return read()
    }

    static func append(_ action: PendingAction) {
        lock.lock(); defer { lock.unlock() }
        var items = read(); items.append(action); write(items)
    }

    static func remove(_ action: PendingAction) {
        lock.lock(); defer { lock.unlock() }
        var items = read()
        if let i = items.firstIndex(of: action) { items.remove(at: i) }
        write(items)
    }

    private static func read() -> [PendingAction] {
        guard let d = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([PendingAction].self, from: d)) ?? []
    }
    private static func write(_ items: [PendingAction]) {
        if let d = try? JSONEncoder().encode(items) { try? d.write(to: url, options: .atomic) }
    }
}
