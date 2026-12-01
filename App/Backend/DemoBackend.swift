import Foundation

/// Backend local pour essayer l'app sans compte Microsoft. Les données sont conservées sur disque.
final class DemoBackend: TodoBackend {
    private struct DB: Codable { var lists: [TodoList]; var tasks: [TodoTask] }
    private var db: DB
    private let url = AppGroup.containerURL.appendingPathComponent("demo.json")

    init() {
        if let d = try? Data(contentsOf: url) {
            let dec = JSONDecoder(); dec.dateDecodingStrategy = .iso8601
            if let db = try? dec.decode(DB.self, from: d) { self.db = db; return }
        }
        self.db = Self.seed()
        save()
    }

    func reset() { db = Self.seed(); save() }

    private func save() {
        let enc = JSONEncoder(); enc.dateEncodingStrategy = .iso8601
        if let d = try? enc.encode(db) { try? d.write(to: url, options: .atomic) }
    }

    func fetchLists() async throws -> [TodoList] { db.lists }

    func fetchTasks(list: TodoList, completed: Bool) async throws -> [TodoTask] {
        db.tasks.filter { $0.listID == list.id && $0.isCompleted == completed }
    }

    func fetchSteps(task: TodoTask) async throws -> [TodoStep] {
        db.tasks.first { $0.id == task.id }?.steps ?? []
    }

    func create(_ task: TodoTask) async throws -> TodoTask {
        var t = task
        t.id = UUID().uuidString
        t.createdAt = Date(); t.modifiedAt = Date()
        t.steps = t.steps.map { var s = $0; if s.id.hasPrefix("local-") { s.id = UUID().uuidString }; return s }
        db.tasks.append(t); save()
        return t
    }

    func update(old: TodoTask, new: TodoTask) async throws -> TodoTask {
        guard let i = db.tasks.firstIndex(where: { $0.id == new.id }) else { throw BackendError(message: "Tâche introuvable.") }
        var t = new
        t.modifiedAt = Date()
        t.steps = t.steps.map { var s = $0; if s.id.hasPrefix("local-") { s.id = UUID().uuidString }; return s }
        if t.isCompleted && !old.isCompleted {
            t.completedAt = Date()
            // Comme Microsoft To Do : une tâche récurrente génère l'occurrence suivante.
            if let r = t.recurrence, let due = t.due {
                var next = t
                next.id = UUID().uuidString
                next.isCompleted = false; next.completedAt = nil
                next.due = Self.next(after: due, r)
                next.reminder = t.reminder.flatMap { rem in
                    next.due.flatMap { Calendar.current.date(bySettingHour: Calendar.current.component(.hour, from: rem),
                                                              minute: Calendar.current.component(.minute, from: rem), second: 0, of: $0) }
                }
                next.steps = next.steps.map { var s = $0; s.isChecked = false; s.id = UUID().uuidString; return s }
                db.tasks.append(next)
            }
        } else if !t.isCompleted { t.completedAt = nil }
        db.tasks[i] = t; save()
        return t
    }

    func delete(_ task: TodoTask) async throws { db.tasks.removeAll { $0.id == task.id }; save() }

    func createList(name: String) async throws -> TodoList {
        let l = TodoList(id: UUID().uuidString, name: name)
        db.lists.append(l); save(); return l
    }

    func renameList(_ list: TodoList, to name: String) async throws {
        if let i = db.lists.firstIndex(where: { $0.id == list.id }) { db.lists[i].name = name; save() }
    }

    func deleteList(_ list: TodoList) async throws {
        db.lists.removeAll { $0.id == list.id }
        db.tasks.removeAll { $0.listID == list.id }
        save()
    }

    static func next(after due: Date, _ r: Recurrence) -> Date {
        let cal = Calendar.current
        switch r {
        case .daily: return due.adding(days: 1)
        case .weekly: return due.adding(days: 7)
        case .monthly: return cal.date(byAdding: .month, value: 1, to: due) ?? due
        case .yearly: return cal.date(byAdding: .year, value: 1, to: due) ?? due
        case .weekdays:
            var d = due.adding(days: 1)
            while cal.isDateInWeekend(d) { d = d.adding(days: 1) }
            return d
        }
    }

    // MARK: Données d'exemple

    private static func seed() -> DB {
        let perso = TodoList(id: "demo-perso", name: "Tâches", isDefault: true)
        let work = TodoList(id: "demo-work", name: "Travail")
        let home = TodoList(id: "demo-home", name: "Maison")
        let courses = TodoList(id: "demo-shop", name: "Courses")
        let today = Date().startOfDay
        func t(_ list: TodoList, _ title: String, p: Priority? = nil, fav: Bool = false, due: Int? = nil,
               notes: String = "", steps: [String] = [], rec: Recurrence? = nil, done: Bool = false) -> TodoTask {
            var x = TodoTask(id: UUID().uuidString, listID: list.id, title: title)
            x.priority = p; x.isFavorite = fav; x.due = due.map { today.adding(days: $0) }
            x.notes = notes; x.recurrence = rec; x.isCompleted = done
            x.steps = steps.map { TodoStep(id: UUID().uuidString, title: $0) }
            x.createdAt = Date().addingTimeInterval(-86400 * 3); x.modifiedAt = Date()
            if done { x.completedAt = Date().addingTimeInterval(-3600) }
            return x
        }
        let tasks = [
            t(work, "Envoyer la facture client Durand", p: .p1, fav: true, due: -1, notes: "Vérifier le montant HT avant envoi."),
            t(work, "Préparer la réunion de lundi", p: .p1, due: 0, steps: ["Rassembler les chiffres", "Relire les slides", "Envoyer l'ordre du jour"]),
            t(work, "Répondre à l'appel d'offres", p: .p2, fav: true, due: 2),
            t(work, "Mettre à jour le planning équipe", p: .p3, due: 5),
            t(work, "Relire le contrat de maintenance"),
            t(perso, "Appeler le garage pour le contrôle technique", p: .p1, fav: true, due: 0),
            t(perso, "Réserver le restaurant pour samedi", p: .p2, due: 1),
            t(perso, "Renouveler l'assurance habitation", p: .p2, due: 12, notes: "Comparer avec deux autres devis."),
            t(perso, "Prendre rendez-vous chez le dentiste", p: .p3, fav: true),
            t(perso, "Faire une sauvegarde des photos", p: .p3, due: 7, rec: .monthly),
            t(home, "Changer l'ampoule du couloir", due: 3),
            t(home, "Sortir les poubelles", due: 0, rec: .weekly),
            t(home, "Réparer le robinet de la cuisine", p: .p2, due: -3),
            t(courses, "Café en grains", fav: true), t(courses, "Lait d'avoine"), t(courses, "Citrons"),
            t(perso, "Payer la taxe foncière", p: .p1, due: -5, done: true),
        ]
        return DB(lists: [perso, work, home, courses], tasks: tasks)
    }
}
