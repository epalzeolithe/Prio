#if os(macOS)
import Foundation
import Network
import SwiftUI
import CoreImage.CIFilterBuiltins

// MARK: - HTTP minimal

struct HTTPRequest {
    var method = "GET"
    var path = "/"
    var query: [String: String] = [:]
    var headers: [String: String] = [:]
    var body = Data()
    var remote = ""
}

struct HTTPResponse {
    var status = 200
    var contentType = "application/json; charset=utf-8"
    var body = Data()
    var extra: [String: String] = [:]

    static func json(_ obj: Any, status: Int = 200) -> HTTPResponse {
        let d = (try? JSONSerialization.data(withJSONObject: obj, options: [.sortedKeys])) ?? Data("{}".utf8)
        return HTTPResponse(status: status, body: d)
    }
    static func error(_ status: Int, _ msg: String) -> HTTPResponse { .json(["error": msg], status: status) }
    static func html(_ s: String) -> HTTPResponse {
        HTTPResponse(contentType: "text/html; charset=utf-8", body: Data(s.utf8),
                     extra: ["Cache-Control": "no-store", "X-Frame-Options": "DENY", "Referrer-Policy": "no-referrer",
                             "Content-Security-Policy": "default-src 'self'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; img-src 'self' data:; connect-src 'self'; frame-ancestors 'none'"])
    }

    func serialized() -> Data {
        let reason = [200: "OK", 204: "No Content", 400: "Bad Request", 401: "Unauthorized", 403: "Forbidden",
                      404: "Not Found", 413: "Payload Too Large", 429: "Too Many Requests", 500: "Internal Server Error"][status] ?? "OK"
        var head = "HTTP/1.1 \(status) \(reason)\r\nContent-Type: \(contentType)\r\nContent-Length: \(body.count)\r\nConnection: close\r\n"
        head += "X-Content-Type-Options: nosniff\r\n"
        for (k, v) in extra { head += "\(k): \(v)\r\n" }
        head += "\r\n"
        return Data(head.utf8) + body
    }
}

// MARK: - Serveur

@MainActor
final class LocalServer: ObservableObject {
    @Published private(set) var isRunning = false
    @Published private(set) var statusText = "Arrêté"
    @Published private(set) var addresses: [String] = []
    @Published private(set) var requestCount = 0

    @Published var enabled: Bool { didSet { UserDefaults.standard.set(enabled, forKey: "server.enabled"); restart() } }
    @Published var port: Int { didSet { UserDefaults.standard.set(port, forKey: "server.port"); if enabled { restart() } } }
    @Published var allowInternet: Bool { didSet { UserDefaults.standard.set(allowInternet, forKey: "server.internet") } }
    @Published private(set) var accessKey: String

    private var listener: NWListener?
    private weak var store: TaskStore?
    private var failures: [String: (count: Int, until: Date)] = [:]
    private let queue = DispatchQueue(label: "prio.server")

    init() {
        let d = UserDefaults.standard
        enabled = d.bool(forKey: "server.enabled")
        port = d.object(forKey: "server.port") as? Int ?? 8731
        allowInternet = d.bool(forKey: "server.internet")
        if let k = Keychain.get("serverKey").flatMap({ String(data: $0, encoding: .utf8) }) { accessKey = k }
        else { accessKey = Self.randomKey(); Keychain.set(Data(accessKey.utf8), for: "serverKey") }
        #if DEBUG
        if let k = d.string(forKey: "debug.key") { accessKey = k }     // tests automatisés uniquement
        #endif
    }

    func attach(_ store: TaskStore) {
        self.store = store
        if enabled, listener == nil { restart() }
    }

    func regenerateKey() {
        accessKey = Self.randomKey()
        Keychain.set(Data(accessKey.utf8), for: "serverKey")
    }

    static func randomKey() -> String {
        var b = [UInt8](repeating: 0, count: 24)
        _ = SecRandomCopyBytes(kSecRandomDefault, b.count, &b)
        return Data(b).base64URL
    }

    // MARK: Cycle de vie

    private func restart() {
        listener?.cancel(); listener = nil
        isRunning = false
        guard enabled else { statusText = "Arrêté"; addresses = []; return }
        guard let nwPort = NWEndpoint.Port(rawValue: UInt16(clamping: port)) else { statusText = "Port invalide"; return }
        do {
            let l = try NWListener(using: .tcp, on: nwPort)
            l.service = NWListener.Service(name: "Prio", type: "_prio._tcp")
            l.stateUpdateHandler = { @Sendable [weak self] state in
                Task { @MainActor in
                    guard let self else { return }
                    switch state {
                    case .ready: self.isRunning = true; self.statusText = "En écoute sur le port \(self.port)"; self.addresses = Self.localAddresses()
                    case .failed(let e): self.isRunning = false; self.statusText = "Erreur : \(e.localizedDescription)"
                    case .cancelled: self.isRunning = false
                    default: break
                    }
                }
            }
            l.newConnectionHandler = { @Sendable [weak self] conn in self?.accept(conn) }
            l.start(queue: queue)
            listener = l
        } catch {
            statusText = "Impossible de démarrer : \(error.localizedDescription)"
        }
    }

    // MARK: Connexions

    nonisolated private func accept(_ conn: NWConnection) {
        conn.start(queue: queue)
        let remote: String = {
            if case .hostPort(let host, _) = conn.endpoint { return "\(host)".components(separatedBy: "%").first ?? "" }
            return ""
        }()
        queue.asyncAfter(deadline: .now() + 20) { conn.cancel() }
        receive(conn, buffer: Data(), remote: remote)
    }

    nonisolated private func receive(_ conn: NWConnection, buffer: Data, remote: String) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { [weak self] data, _, done, error in
            guard let self else { conn.cancel(); return }
            var buf = buffer
            if let data { buf.append(data) }
            if buf.count > 1_200_000 { self.send(conn, .error(413, "Requête trop grande")); return }
            switch Self.parse(buf) {
            case .complete(var req):
                req.remote = remote
                Task { @MainActor in
                    let resp = await self.handle(req)
                    self.send(conn, resp)
                }
            case .incomplete:
                if done || error != nil { conn.cancel() } else { self.receive(conn, buffer: buf, remote: remote) }
            case .invalid:
                self.send(conn, .error(400, "Requête invalide"))
            }
        }
    }

    nonisolated private func send(_ conn: NWConnection, _ r: HTTPResponse) {
        conn.send(content: r.serialized(), contentContext: .finalMessage, isComplete: true, completion: .contentProcessed { _ in conn.cancel() })
    }

    enum ParseResult { case complete(HTTPRequest), incomplete, invalid }

    nonisolated static func parse(_ data: Data) -> ParseResult {
        guard let sep = data.range(of: Data("\r\n\r\n".utf8)) else { return data.count > 32_000 ? .invalid : .incomplete }
        guard let head = String(data: data[..<sep.lowerBound], encoding: .utf8) else { return .invalid }
        var lines = head.components(separatedBy: "\r\n")
        let first = lines.removeFirst().split(separator: " ")
        guard first.count >= 2 else { return .invalid }
        var req = HTTPRequest()
        req.method = String(first[0]).uppercased()
        let target = String(first[1])
        let parts = target.split(separator: "?", maxSplits: 1)
        req.path = String(parts.first ?? "/").removingPercentEncoding ?? "/"
        if parts.count > 1 {
            for pair in parts[1].split(separator: "&") {
                let kv = pair.split(separator: "=", maxSplits: 1)
                if let k = kv.first { req.query[String(k).removingPercentEncoding ?? ""] = kv.count > 1 ? (String(kv[1]).removingPercentEncoding ?? "") : "" }
            }
        }
        for l in lines {
            if let i = l.firstIndex(of: ":") { req.headers[l[..<i].lowercased()] = l[l.index(after: i)...].trimmingCharacters(in: .whitespaces) }
        }
        let length = Int(req.headers["content-length"] ?? "0") ?? 0
        if length > 1_000_000 { return .invalid }
        let body = data[sep.upperBound...]
        if body.count < length { return .incomplete }
        req.body = Data(body.prefix(length))
        return .complete(req)
    }

    // MARK: Routage

    private func handle(_ req: HTTPRequest) async -> HTTPResponse {
        requestCount += 1
        let forwarded = req.headers["x-forwarded-for"] ?? req.headers["cf-connecting-ip"] ?? req.headers["x-real-ip"]
        let client = forwarded?.components(separatedBy: ",").first?.trimmingCharacters(in: .whitespaces) ?? req.remote
        let viaProxy = forwarded != nil || req.headers["tailscale-user-login"] != nil || req.headers["cf-ray"] != nil
        if !allowInternet && (viaProxy || !Self.isPrivate(req.remote)) { return .error(403, "Accès Internet désactivé dans Prio.") }

        if req.method == "GET", req.path == "/" || req.path == "/index.html" { return .html(WebUI.page) }
        if req.method == "GET", req.path == "/api/health" { return .json(["ok": true, "app": "Prio"]) }
        guard req.path.hasPrefix("/api/") else { return .error(404, "Introuvable") }

        // Authentification + anti force brute
        if let f = failures[client], f.until > Date(), f.count >= 8 { return .error(429, "Trop d'essais. Réessayez dans une minute.") }
        let supplied = req.headers["authorization"].flatMap { $0.hasPrefix("Bearer ") ? String($0.dropFirst(7)) : nil } ?? req.headers["x-prio-key"] ?? ""
        guard Self.constantTimeEqual(supplied, accessKey) else {
            var f = failures[client] ?? (0, Date())
            f = (f.until > Date() ? f.count + 1 : 1, Date().addingTimeInterval(60))
            failures[client] = f
            return .error(401, "Clé d'accès invalide")
        }
        failures[client] = nil
        guard let store, store.mode != .none else { return .error(503, "Prio n'est pas connectée à un compte.") }
        return await route(req, store)
    }

    private func route(_ req: HTTPRequest, _ store: TaskStore) async -> HTTPResponse {
        let seg = req.path.split(separator: "/").map(String.init)      // ["api", "tasks", id]
        let body = (try? JSONSerialization.jsonObject(with: req.body)) as? [String: Any] ?? [:]
        switch (req.method, seg.count > 1 ? seg[1] : "", seg.count) {
        case ("GET", "state", 2):
            if req.query["completed"] == "1" { for l in store.lists { await store.loadCompleted(for: .list(l.id)) } }
            return .json(state(store))
        case ("POST", "refresh", 2):
            await store.refresh(); return .json(state(store))
        case ("POST", "tasks", 2):
            var created: TodoTask?
            if let text = body["text"] as? String {
                created = store.add(text: text, listID: body["listId"] as? String,
                                    priority: (body["priority"] as? Int).flatMap(Priority.init(rawValue:)), favorite: body["favorite"] as? Bool ?? false)
            } else if let title = (body["title"] as? String)?.trimmingCharacters(in: .whitespaces), !title.isEmpty,
                      let listID = body["listId"] as? String ?? store.defaultList?.id {
                var t = TodoTask.new(title: title, listID: listID)
                apply(body, to: &t)
                created = store.insert(t)
            }
            guard let created else { return .error(400, "Tâche invalide") }
            await store.waitForSync()
            let id = store.resolvedID(created.id)
            return .json(["task": store.task(id).map(encode) ?? encode(created)], status: 200)
        case ("PATCH", "tasks", 3), ("POST", "tasks", 3):
            let id = seg[2]
            guard var t = store.task(id) else { return .error(404, "Tâche introuvable") }
            apply(body, to: &t)
            store.update(t)
            return .json(["task": encode(store.task(id) ?? t)])
        case ("DELETE", "tasks", 3):
            guard let t = store.task(seg[2]) else { return .error(404, "Tâche introuvable") }
            store.delete(t)
            return .json(["ok": true])
        case ("POST", "lists", 2):
            guard let name = (body["name"] as? String)?.trimmingCharacters(in: .whitespaces), !name.isEmpty else { return .error(400, "Nom requis") }
            store.createList(name: name)
            return .json(["ok": true])
        default:
            return .error(404, "Route inconnue")
        }
    }

    private func apply(_ b: [String: Any], to t: inout TodoTask) {
        if let v = b["title"] as? String { t.title = v }
        if b.keys.contains("priority") { t.priority = (b["priority"] as? Int).flatMap(Priority.init(rawValue:)) }
        if let v = b["favorite"] as? Bool { t.isFavorite = v }
        if let v = b["completed"] as? Bool { t.isCompleted = v; t.completedAt = v ? Date() : nil }
        if let v = b["notes"] as? String { t.notes = v }
        if let v = b["listId"] as? String, store?.list(v) != nil { t.listID = v }
        if b.keys.contains("due") {
            if let s = b["due"] as? String, !s.isEmpty {
                let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; f.locale = Locale(identifier: "en_US_POSIX")
                t.due = f.date(from: s)
            } else { t.due = nil; t.recurrence = nil }
        }
    }

    // MARK: JSON

    private func encode(_ t: TodoTask) -> [String: Any] {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; f.locale = Locale(identifier: "en_US_POSIX")
        var d: [String: Any] = [
            "id": t.id, "listId": t.listID, "title": t.title, "favorite": t.isFavorite, "completed": t.isCompleted,
            "notes": t.notes, "steps": t.steps.map { ["id": $0.id, "title": $0.title, "done": $0.isChecked] },
        ]
        d["priority"] = t.priority?.rawValue ?? NSNull()
        d["due"] = t.due.map { f.string(from: $0) } ?? NSNull()
        d["reminder"] = t.reminder.map { ISO8601DateFormatter().string(from: $0) } ?? NSNull()
        d["recurrence"] = t.recurrence?.rawValue ?? NSNull()
        return d
    }

    private func state(_ store: TaskStore) -> [String: Any] {
        [
            "lists": store.lists.map { ["id": $0.id, "name": $0.name, "default": $0.isDefault, "count": store.count(.list($0.id))] },
            "tasks": store.tasks.filter { !$0.isLocalOnly || true }.map(encode),
            "demo": store.mode == .demo,
        ]
    }

    // MARK: Réseau

    nonisolated static func constantTimeEqual(_ a: String, _ b: String) -> Bool {
        let x = Array(a.utf8), y = Array(b.utf8)
        var diff = x.count ^ y.count
        for i in 0..<max(x.count, y.count) { diff |= Int((i < x.count ? x[i] : 0) ^ (i < y.count ? y[i] : 0)) }
        return diff == 0
    }

    nonisolated static func isPrivate(_ host: String) -> Bool {
        let h = host.lowercased()
        if h.isEmpty || h == "::1" || h.hasPrefix("fe80") || h.hasPrefix("fc") || h.hasPrefix("fd") || h.hasPrefix("::ffff:127.") { return true }
        let v4 = h.hasPrefix("::ffff:") ? String(h.dropFirst(7)) : h
        let p = v4.split(separator: ".").compactMap { Int($0) }
        guard p.count == 4 else { return false }
        return p[0] == 10 || p[0] == 127 || (p[0] == 192 && p[1] == 168) || (p[0] == 172 && (16...31).contains(p[1]))
            || (p[0] == 169 && p[1] == 254) || (p[0] == 100 && (64...127).contains(p[1]))   // 100.64/10 : Tailscale
    }

    static func localAddresses() -> [String] {
        var out: [String] = []
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return [] }
        defer { freeifaddrs(ifaddr) }
        for ptr in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let i = ptr.pointee
            guard i.ifa_addr.pointee.sa_family == UInt8(AF_INET), (i.ifa_flags & UInt32(IFF_UP)) != 0, (i.ifa_flags & UInt32(IFF_LOOPBACK)) == 0 else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            getnameinfo(i.ifa_addr, socklen_t(i.ifa_addr.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST)
            out.append(String(cString: host))
        }
        return out
    }

    /// Adresse à partager (QR) : l'hôte .local, sinon la première IPv4.
    var primaryURL: String {
        let host = addresses.first ?? ProcessInfo.processInfo.hostName
        return "http://\(host):\(port)"
    }
    var shareURL: String { primaryURL + "/#key=" + accessKey }

    func qrImage(for text: String) -> NSImage? {
        let f = CIFilter.qrCodeGenerator()
        f.message = Data(text.utf8); f.correctionLevel = "M"
        guard let out = f.outputImage?.transformed(by: CGAffineTransform(scaleX: 8, y: 8)) else { return nil }
        let rep = NSCIImageRep(ciImage: out)
        let img = NSImage(size: rep.size); img.addRepresentation(rep)
        return img
    }
}
#endif
