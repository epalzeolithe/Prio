import SwiftUI

enum SmartList: String, CaseIterable, Identifiable, Codable {
    case today, planned, favorites, p1, p2, p3, triage, all, completed
    var id: String { rawValue }

    var title: String {
        switch self {
        case .today: return "Aujourd'hui"
        case .planned: return "Planifié"
        case .favorites: return "Favoris"
        case .p1: return "P1 · Urgente"
        case .p2: return "P2 · Haute"
        case .p3: return "P3 · Moyenne"
        case .triage: return "À trier"
        case .all: return "Toutes"
        case .completed: return "Terminées"
        }
    }
    var shortTitle: String {
        switch self {
        case .p1: return "P1"
        case .p2: return "P2"
        case .p3: return "P3"
        default: return title
        }
    }
    var symbol: String {
        switch self {
        case .today: return "sun.max.fill"
        case .planned: return "calendar"
        case .favorites: return "star.fill"
        case .p1: return "flag.fill"
        case .p2: return "flag.fill"
        case .p3: return "flag.fill"
        case .triage: return "questionmark.circle.fill"
        case .all: return "tray.full.fill"
        case .completed: return "checkmark.circle.fill"
        }
    }
    var color: Color {
        switch self {
        case .today: return .blue
        case .planned: return .red
        case .favorites: return .yellow
        case .p1: return Priority.p1.color
        case .p2: return Priority.p2.color
        case .p3: return Priority.p3.color
        case .triage: return .brown
        case .all: return .indigo
        case .completed: return .gray
        }
    }
}

enum Selection: Hashable {
    case smart(SmartList)
    case list(String)

    static let initial = Selection.smart(.all)
}

enum TaskSort: String, CaseIterable, Identifiable {
    case smart, due, priority, title, created
    var id: String { rawValue }
    var label: String {
        switch self {
        case .smart: return "Intelligent"
        case .due: return "Échéance"
        case .priority: return "Priorité"
        case .title: return "Titre"
        case .created: return "Création"
        }
    }
}

enum TaskGrouping: String, CaseIterable, Identifiable {
    case none, priority, due, list
    var id: String { rawValue }
    var label: String {
        switch self {
        case .none: return "Aucun"
        case .priority: return "Priorité"
        case .due: return "Échéance"
        case .list: return "Liste"
        }
    }
}

