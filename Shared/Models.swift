import Foundation

// MARK: - Priorité

/// Priorité P1 (la plus haute) à P3. Stockée dans le titre de la tâche ("P1 Appeler Paul")
/// pour rester visible et synchronisée dans l'app Microsoft To Do officielle.
enum Priority: Int, CaseIterable, Codable, Comparable, Identifiable {
    case p1 = 1, p2 = 2, p3 = 3

    var id: Int { rawValue }
    var label: String { "P\(rawValue)" }
    var name: String {
        switch self {
        case .p1: return "Urgente"
        case .p2: return "Haute"
        case .p3: return "Moyenne"
        }
    }
    static func < (a: Priority, b: Priority) -> Bool { a.rawValue < b.rawValue }
}

// MARK: - Récurrence

enum Recurrence: String, Codable, CaseIterable, Identifiable {
    case daily, weekdays, weekly, monthly, yearly
    var id: String { rawValue }
    var label: String {
        switch self {
        case .daily: return "Tous les jours"
        case .weekdays: return "Du lundi au vendredi"
        case .weekly: return "Toutes les semaines"
        case .monthly: return "Tous les mois"
        case .yearly: return "Tous les ans"
        }
    }
}

// MARK: - Liste

struct TodoList: Identifiable, Codable, Hashable {
    var id: String
    var name: String
    var isDefault: Bool = false
    var isShared: Bool = false
    /// Listes spéciales gérées par Microsoft (ex. "Tâches signalées par e-mail").
    var isSystem: Bool = false
}

// MARK: - Étape (sous-tâche)

struct TodoStep: Identifiable, Codable, Hashable {
    var id: String
    var title: String
    var isChecked: Bool = false
}

// MARK: - Tâche

struct TodoTask: Identifiable, Codable, Hashable {
    var id: String
    var listID: String
    /// Titre sans le préfixe de priorité.
    var title: String
    var priority: Priority?
    /// Favori = importance "haute" dans Microsoft To Do (l'étoile).
    var isFavorite: Bool = false
    var isCompleted: Bool = false
    /// Jour d'échéance (début de journée locale).
    var due: Date?
    var reminder: Date?
    var notes: String = ""
    var steps: [TodoStep] = []
    var recurrence: Recurrence?
    var createdAt: Date?
    var modifiedAt: Date?
    var completedAt: Date?

    static func new(title: String, listID: String) -> TodoTask {
        TodoTask(id: "local-" + UUID().uuidString, listID: listID, title: title)
    }

    var isLocalOnly: Bool { id.hasPrefix("local-") }

    var isOverdue: Bool {
        guard let due, !isCompleted else { return false }
        return due < Calendar.current.startOfDay(for: Date())
    }
    var isDueToday: Bool {
        guard let due else { return false }
        return Calendar.current.isDateInToday(due)
    }
    var stepsDone: Int { steps.filter(\.isChecked).count }
}

extension TodoTask {
    /// Ordre « intelligent » : ouvertes, priorité, favoris, échéance, titre.
    static func smartOrder(_ a: TodoTask, _ b: TodoTask) -> Bool {
        if a.isCompleted != b.isCompleted { return !a.isCompleted }
        let pa = a.priority?.rawValue ?? 9, pb = b.priority?.rawValue ?? 9
        if pa != pb { return pa < pb }
        if a.isFavorite != b.isFavorite { return a.isFavorite }
        switch (a.due, b.due) {
        case let (x?, y?) where x != y: return x < y
        case (_?, nil): return true
        case (nil, _?): return false
        default: break
        }
        return a.title.localizedCaseInsensitiveCompare(b.title) == .orderedAscending
    }
}

// MARK: - Codec du préfixe de priorité

enum TitleCodec {
    private static let regex = try! NSRegularExpression(
        pattern: #"^\s*(?:[\[\(]\s*)?[Pp]([1-3])(?:\s*[\]\)])?(?=[\s:\-–—]|$)[\s:\-–—]*"#)

    /// "P1 Appeler Paul" → (.p1, "Appeler Paul")
    static func parse(_ raw: String) -> (priority: Priority?, title: String) {
        let ns = raw as NSString
        guard let m = regex.firstMatch(in: raw, range: NSRange(location: 0, length: ns.length)),
              let p = Int(ns.substring(with: m.range(at: 1))).flatMap(Priority.init(rawValue:))
        else { return (nil, raw.trimmingCharacters(in: .whitespaces)) }
        let rest = ns.substring(from: m.range.upperBound).trimmingCharacters(in: .whitespaces)
        return (p, rest)
    }

    /// (.p2, "Faire X") → "P2 Faire X"
    static func compose(priority: Priority?, title: String) -> String {
        guard let priority else { return title }
        return title.isEmpty ? priority.label : "\(priority.label) \(title)"
    }
}

// MARK: - Dates

extension Date {
    var startOfDay: Date { Calendar.current.startOfDay(for: self) }
    func adding(days: Int) -> Date { Calendar.current.date(byAdding: .day, value: days, to: self) ?? self }
}
