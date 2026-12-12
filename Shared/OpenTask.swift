import Foundation
import AppIntents

/// Lien « ouvrir cette tâche » utilisé par les widgets : prio://task?id=…
enum TaskLink {
    static func url(_ taskID: String) -> URL {
        var c = URLComponents()
        c.scheme = "prio"; c.host = "task"
        c.queryItems = [URLQueryItem(name: "id", value: taskID)]
        return c.url!
    }
    static func taskID(from url: URL) -> String? {
        guard url.scheme == "prio", url.host == "task" else { return nil }
        return URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "id" }?.value
    }
}

/// Même action pour les widgets de petite taille, qui n'acceptent pas les liens.
struct OpenTaskIntent: AppIntent {
    static var title: LocalizedStringResource = "Ouvrir la tâche"
    static var isDiscoverable: Bool { false }
    static var supportedModes: IntentModes { .foreground }

    static let requested = Notification.Name("PrioOpenTask")
    private static let key = "openTask"

    @Parameter(title: "Identifiant") var taskID: String

    init() {}
    init(taskID: String) { self.taskID = taskID }

    func perform() async throws -> some IntentResult {
        // Mémorisé au cas où l'app démarre à peine et n'écoute pas encore.
        AppGroup.defaults.set(taskID, forKey: Self.key)
        NotificationCenter.default.post(name: Self.requested, object: nil)
        return .result()
    }

    static func takeRequest() -> String? {
        defer { AppGroup.defaults.removeObject(forKey: key) }
        return AppGroup.defaults.string(forKey: key)
    }
}
