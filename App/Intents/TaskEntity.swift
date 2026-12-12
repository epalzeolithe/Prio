import AppIntents

/// Tâche désignable à la voix (« Termine *appeler le garage* »). Source : l'instantané partagé avec les widgets.
struct TaskEntity: AppEntity {
    static var typeDisplayRepresentation = TypeDisplayRepresentation(name: "Tâche")
    static var defaultQuery = TaskQuery()

    var id: String
    var title: String
    var listID: String
    var priority: Int?
    var dueText: String?

    var displayRepresentation: DisplayRepresentation {
        let prefix = priority.map { "P\($0) · " } ?? ""
        return DisplayRepresentation(title: "\(prefix + title)", subtitle: dueText.map { "\($0)" })
    }

    init(_ t: WidgetTask) {
        id = t.id; title = t.title; listID = t.listID; priority = t.priority
        dueText = t.due.map { Theme.dueText($0) }
    }
}

struct TaskQuery: EntityStringQuery {
    private func all() -> [TaskEntity] { SnapshotStore.load().tasks.map(TaskEntity.init) }

    func entities(for identifiers: [String]) async throws -> [TaskEntity] {
        all().filter { identifiers.contains($0.id) }
    }

    func suggestedEntities() async throws -> [TaskEntity] { Array(all().prefix(25)) }

    /// Tous les mots dits doivent apparaître dans le titre (sans accents ni casse) ; les meilleurs d'abord.
    func entities(matching string: String) async throws -> [TaskEntity] {
        func norm(_ s: String) -> String { s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current) }
        let words = norm(string).split(separator: " ").map(String.init).filter { $0.count > 1 }
        guard !words.isEmpty else { return try await suggestedEntities() }
        return all().filter { t in let n = norm(t.title); return words.allSatisfy { n.contains($0) } }
    }
}

enum PriorityOption: String, AppEnum {
    case p1, p2, p3, none
    static var typeDisplayRepresentation = TypeDisplayRepresentation(name: "Priorité")
    static var caseDisplayRepresentations: [PriorityOption: DisplayRepresentation] = [
        .p1: "P1 · Urgente", .p2: "P2 · Haute", .p3: "P3 · Moyenne", .none: "À trier",
    ]
    var value: Int? { Int(rawValue.dropFirst()) }
}
