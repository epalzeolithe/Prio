import SwiftUI

extension Priority {
    var color: Color {
        switch self {
        case .p1: return Color(red: 1.0, green: 0.27, blue: 0.23)
        case .p2: return Color(red: 1.0, green: 0.62, blue: 0.04)
        case .p3: return Color(red: 0.25, green: 0.55, blue: 1.0)
        }
    }
}

extension Optional where Wrapped == Priority {
    var color: Color { self?.color ?? .secondary }
}

enum Theme {
    static let accent = Color(red: 0.36, green: 0.35, blue: 0.95)
    static let accent2 = Color(red: 0.62, green: 0.30, blue: 0.95)
    static let gradient = LinearGradient(colors: [accent, accent2], startPoint: .topLeading, endPoint: .bottomTrailing)
    static let favorite = Color(red: 1.0, green: 0.8, blue: 0.0)

    static func dueText(_ d: Date, short: Bool = false) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(d) { return "Aujourd'hui" }
        if cal.isDateInTomorrow(d) { return "Demain" }
        if cal.isDateInYesterday(d) { return "Hier" }
        let f = DateFormatter()
        f.locale = Locale(identifier: "fr_FR")
        let days = cal.dateComponents([.day], from: Date().startOfDay, to: d).day ?? 0
        f.dateFormat = (0..<7).contains(days) ? "EEEE" : (cal.component(.year, from: d) == cal.component(.year, from: Date()) ? "d MMM" : "d MMM yyyy")
        return f.string(from: d).capitalized(with: f.locale)
    }
}
