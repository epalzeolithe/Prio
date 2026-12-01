import Foundation

// MARK: - Formats Microsoft Graph

private struct GList: Decodable {
    var id: String
    var displayName: String
    var wellknownListName: String?
    var isShared: Bool?
}

private struct GDateTime: Codable {
    var dateTime: String
    var timeZone: String
}

private struct GBody: Codable { var content: String?; var contentType: String? }

private struct GStep: Codable {
    var id: String
    var displayName: String
    var isChecked: Bool
}

private struct GRecurrence: Codable {
    struct Pattern: Codable {
        var type: String
        var interval: Int
        var daysOfWeek: [String]?
        var dayOfMonth: Int?
        var month: Int?
        var firstDayOfWeek: String?
        var index: String?
    }
    struct Range: Codable { var type: String; var startDate: String? }
    var pattern: Pattern
    var range: Range
}

private struct GTask: Decodable {
    var id: String
    var title: String?
    var importance: String?
    var status: String?
    var body: GBody?
    var dueDateTime: GDateTime?
    var reminderDateTime: GDateTime?
    var createdDateTime: String?
    var lastModifiedDateTime: String?
    var completedDateTime: GDateTime?
    var recurrence: GRecurrence?
    var checklistItems: [GStep]?
}

private struct GPage<T: Decodable>: Decodable {
    var value: [T]
    var nextLink: String?
    enum CodingKeys: String, CodingKey { case value; case nextLink = "@odata.nextLink" }
}

// MARK: - Dates Graph

enum GraphDate {
    private static let utc = TimeZone(identifier: "UTC")!

    private static func formatter(_ tz: TimeZone, _ fmt: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = tz; f.dateFormat = fmt
        return f
    }

    /// "2026-12-01T00:00:00.0000000" + fuseau → instant
    static func parse(_ g: (dateTime: String, timeZone: String)) -> Date? {
        let tz = TimeZone(identifier: g.timeZone) ?? (g.timeZone == "UTC" ? utc : utc)
        return formatter(tz, "yyyy-MM-dd'T'HH:mm:ss").date(from: String(g.dateTime.prefix(19)))
    }

    /// Jour d'échéance : on lit Y-M-D tels quels et on les reconstruit en local.
    static func parseDay(_ g: (dateTime: String, timeZone: String)) -> Date? {
        let s = String(g.dateTime.prefix(10))
        return formatter(.current, "yyyy-MM-dd").date(from: s)
    }

    static func encodeDay(_ d: Date) -> [String: String] {
        ["dateTime": formatter(.current, "yyyy-MM-dd").string(from: d) + "T00:00:00.0000000", "timeZone": "UTC"]
    }

    static func encodeInstant(_ d: Date) -> [String: String] {
        ["dateTime": formatter(utc, "yyyy-MM-dd'T'HH:mm:ss").string(from: d) + ".0000000", "timeZone": "UTC"]
    }

    static func parseISO(_ s: String?) -> Date? {
        guard let s else { return nil }
        return formatter(utc, "yyyy-MM-dd'T'HH:mm:ss").date(from: String(s.prefix(19)))
    }
}

// MARK: - Backend Graph

final class GraphBackend: TodoBackend {
    private let base = "https://graph.microsoft.com/v1.0/me/todo"
    private let session = URLSession(configuration: .default)
    private var expandUnsupported = false

    // MARK: Requête générique

    private func send(_ method: String, _ url: URL, body: Any? = nil, retried: Bool = false, attempt: Int = 0) async throws -> Data {
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.timeoutInterval = 30
        req.setValue("Bearer \(try await TokenManager.shared.validAccessToken(forceRefresh: retried))", forHTTPHeaderField: "Authorization")
        if let body {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let (data, resp) = try await session.data(for: req)
        let http = resp as! HTTPURLResponse
        switch http.statusCode {
        case 200..<300: return data
        case 401 where !retried: return try await send(method, url, body: body, retried: true, attempt: attempt)
        case 429 where attempt < 3, 503 where attempt < 3, 504 where attempt < 3:
            let wait = Double(http.value(forHTTPHeaderField: "Retry-After") ?? "") ?? Double(2 << attempt)
            try await Task.sleep(nanoseconds: UInt64(min(wait, 20) * 1_000_000_000))
            return try await send(method, url, body: body, retried: retried, attempt: attempt + 1)
        default:
            let msg = ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any])
                .flatMap { $0["error"] as? [String: Any] }.flatMap { $0["message"] as? String }
            throw BackendError(message: "Microsoft Graph (\(http.statusCode)) : \(msg ?? "erreur inconnue")")
        }
    }

    private func url(_ path: String, _ query: [String: String] = [:]) -> URL {
        var c = URLComponents(string: base + path)!
        if !query.isEmpty { c.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) } }
        return c.url!
    }

    private func pages<T: Decodable>(_ first: URL, cap: Int = 2000) async throws -> [T] {
        var out: [T] = []
        var next: URL? = first
        while let u = next, out.count < cap {
            let data = try await send("GET", u)
            let page = try JSONDecoder().decode(GPage<T>.self, from: data)
            out += page.value
            next = page.nextLink.flatMap(URL.init(string:))
        }
        return out
    }

    // MARK: Listes

    func fetchLists() async throws -> [TodoList] {
        let lists: [GList] = try await pages(url("/lists"))
        return lists.map {
            TodoList(id: $0.id, name: $0.displayName,
                     isDefault: $0.wellknownListName == "defaultList",
                     isShared: $0.isShared ?? false,
                     isSystem: $0.wellknownListName == "flaggedEmails")
        }
    }

    func createList(name: String) async throws -> TodoList {
        let d = try await send("POST", url("/lists"), body: ["displayName": name])
        let g = try JSONDecoder().decode(GList.self, from: d)
        return TodoList(id: g.id, name: g.displayName)
    }

    func renameList(_ list: TodoList, to name: String) async throws {
        _ = try await send("PATCH", url("/lists/\(list.id)"), body: ["displayName": name])
    }

    func deleteList(_ list: TodoList) async throws {
        _ = try await send("DELETE", url("/lists/\(list.id)"))
    }

    // MARK: Tâches

    func fetchTasks(list: TodoList, completed: Bool) async throws -> [TodoTask] {
        var q = ["$top": "100", "$filter": completed ? "status eq 'completed'" : "status ne 'completed'"]
        if !expandUnsupported && !completed { q["$expand"] = "checklistItems" }
        let items: [GTask]
        do {
            items = try await pages(url("/lists/\(list.id)/tasks", q), cap: completed ? 300 : 2000)
        } catch where q["$expand"] != nil {
            expandUnsupported = true
            q["$expand"] = nil
            items = try await pages(url("/lists/\(list.id)/tasks", q), cap: 2000)
        }
        return items.map { convert($0, listID: list.id) }
    }

    func fetchSteps(task: TodoTask) async throws -> [TodoStep] {
        let g: [GStep] = try await pages(url("/lists/\(task.listID)/tasks/\(task.id)/checklistItems"))
        return g.map { TodoStep(id: $0.id, title: $0.displayName, isChecked: $0.isChecked) }
    }

    func create(_ task: TodoTask) async throws -> TodoTask {
        var body = fields(for: task, old: nil)
        body["title"] = TitleCodec.compose(priority: task.priority, title: task.title)
        let d = try await send("POST", url("/lists/\(task.listID)/tasks"), body: body)
        var created = convert(try JSONDecoder().decode(GTask.self, from: d), listID: task.listID)
        // Étapes
        for s in task.steps where !s.title.isEmpty {
            let sd = try await send("POST", url("/lists/\(task.listID)/tasks/\(created.id)/checklistItems"),
                                    body: ["displayName": s.title, "isChecked": s.isChecked])
            if let g = try? JSONDecoder().decode(GStep.self, from: sd) {
                created.steps.append(TodoStep(id: g.id, title: g.displayName, isChecked: g.isChecked))
            }
        }
        return created
    }

    func update(old: TodoTask, new: TodoTask) async throws -> TodoTask {
        var result = new
        var body = fields(for: new, old: old)
        if old.title != new.title || old.priority != new.priority {
            body["title"] = TitleCodec.compose(priority: new.priority, title: new.title)
        }
        if !body.isEmpty {
            let d = try await send("PATCH", url("/lists/\(new.listID)/tasks/\(new.id)"), body: body)
            let steps = new.steps
            result = convert(try JSONDecoder().decode(GTask.self, from: d), listID: new.listID)
            result.steps = steps
        }
        if old.steps != new.steps { result.steps = try await syncSteps(old: old, new: new) }
        return result
    }

    func delete(_ task: TodoTask) async throws {
        _ = try await send("DELETE", url("/lists/\(task.listID)/tasks/\(task.id)"))
    }

    // MARK: Étapes

    private func syncSteps(old: TodoTask, new: TodoTask) async throws -> [TodoStep] {
        let base = "/lists/\(new.listID)/tasks/\(new.id)/checklistItems"
        let newIDs = Set(new.steps.map(\.id))
        for s in old.steps where !newIDs.contains(s.id) && !s.id.hasPrefix("local-") {
            _ = try await send("DELETE", url("\(base)/\(s.id)"))
        }
        var out: [TodoStep] = []
        for s in new.steps {
            if s.id.hasPrefix("local-") {
                let d = try await send("POST", url(base), body: ["displayName": s.title, "isChecked": s.isChecked])
                let g = try JSONDecoder().decode(GStep.self, from: d)
                out.append(TodoStep(id: g.id, title: g.displayName, isChecked: g.isChecked))
            } else {
                if let o = old.steps.first(where: { $0.id == s.id }), o != s {
                    _ = try await send("PATCH", url("\(base)/\(s.id)"), body: ["displayName": s.title, "isChecked": s.isChecked])
                }
                out.append(s)
            }
        }
        return out
    }

    // MARK: Conversion

    private func fields(for t: TodoTask, old: TodoTask?) -> [String: Any] {
        var b: [String: Any] = [:]
        if old == nil || old!.isFavorite != t.isFavorite { b["importance"] = t.isFavorite ? "high" : "normal" }
        if old == nil || old!.isCompleted != t.isCompleted { b["status"] = t.isCompleted ? "completed" : "notStarted" }
        if old == nil || old!.notes != t.notes { b["body"] = ["content": t.notes, "contentType": "text"] }
        if old == nil || old!.due != t.due || old!.recurrence != t.recurrence {
            if let due = t.due {
                b["dueDateTime"] = GraphDate.encodeDay(due)
            } else if old?.due != nil { b["dueDateTime"] = NSNull() }
            if old?.recurrence != t.recurrence || old == nil {
                if let r = t.recurrence, let due = t.due { b["recurrence"] = recurrenceJSON(r, due: due) }
                else if old?.recurrence != nil { b["recurrence"] = NSNull() }
            }
        }
        if old == nil || old!.reminder != t.reminder {
            if let r = t.reminder { b["isReminderOn"] = true; b["reminderDateTime"] = GraphDate.encodeInstant(r) }
            else if old?.reminder != nil { b["isReminderOn"] = false }
        }
        return b
    }

    private func recurrenceJSON(_ r: Recurrence, due: Date) -> [String: Any] {
        let cal = Calendar.current
        let days = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]
        let weekday = days[cal.component(.weekday, from: due) - 1]
        var pattern: [String: Any]
        switch r {
        case .daily: pattern = ["type": "daily", "interval": 1]
        case .weekdays: pattern = ["type": "weekly", "interval": 1, "firstDayOfWeek": "monday",
                                   "daysOfWeek": ["monday", "tuesday", "wednesday", "thursday", "friday"]]
        case .weekly: pattern = ["type": "weekly", "interval": 1, "firstDayOfWeek": "monday", "daysOfWeek": [weekday]]
        case .monthly: pattern = ["type": "absoluteMonthly", "interval": 1, "dayOfMonth": cal.component(.day, from: due)]
        case .yearly: pattern = ["type": "absoluteYearly", "interval": 1,
                                 "dayOfMonth": cal.component(.day, from: due), "month": cal.component(.month, from: due)]
        }
        let start = GraphDate.encodeDay(due)["dateTime"]!.prefix(10)
        return ["pattern": pattern, "range": ["type": "noEnd", "startDate": String(start)]]
    }

    private func convert(_ g: GTask, listID: String) -> TodoTask {
        let (prio, title) = TitleCodec.parse(g.title ?? "")
        var t = TodoTask(id: g.id, listID: listID, title: title)
        t.priority = prio
        t.isFavorite = g.importance == "high"
        t.isCompleted = g.status == "completed"
        t.notes = g.body?.contentType == "html" ? Self.stripHTML(g.body?.content ?? "") : (g.body?.content ?? "")
        t.due = g.dueDateTime.flatMap { GraphDate.parseDay(($0.dateTime, $0.timeZone)) }
        t.reminder = g.reminderDateTime.flatMap { GraphDate.parse(($0.dateTime, $0.timeZone)) }
        t.createdAt = GraphDate.parseISO(g.createdDateTime)
        t.modifiedAt = GraphDate.parseISO(g.lastModifiedDateTime)
        t.completedAt = g.completedDateTime.flatMap { GraphDate.parse(($0.dateTime, $0.timeZone)) }
        t.steps = (g.checklistItems ?? []).map { TodoStep(id: $0.id, title: $0.displayName, isChecked: $0.isChecked) }
        if let r = g.recurrence?.pattern {
            switch r.type {
            case "daily": t.recurrence = .daily
            case "weekly": t.recurrence = (r.daysOfWeek?.count ?? 0) == 5 ? .weekdays : .weekly
            case "absoluteMonthly", "relativeMonthly": t.recurrence = .monthly
            case "absoluteYearly", "relativeYearly": t.recurrence = .yearly
            default: break
            }
        }
        return t
    }

    private static func stripHTML(_ s: String) -> String {
        s.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
