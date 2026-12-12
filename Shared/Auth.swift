import Foundation
import Security
import CryptoKit

// MARK: - Keychain partagé (app + widgets)

enum Keychain {
    static var accessGroup: String? {
        (Bundle.main.object(forInfoDictionaryKey: "KeychainGroup") as? String).flatMap {
            $0.contains("$(") ? nil : $0
        }
    }

    private static func query(_ key: String, group: Bool) -> [String: Any] {
        var q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "com.arnaudcapdepon.Prio",
            kSecAttrAccount as String: key,
            kSecUseDataProtectionKeychain as String: true,
        ]
        if group, let g = accessGroup { q[kSecAttrAccessGroup as String] = g }
        return q
    }

    static func set(_ data: Data, for key: String) {
        for group in [true, false] {
            var q = query(key, group: group)
            SecItemDelete(q as CFDictionary)
            q[kSecValueData as String] = data
            q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
            if SecItemAdd(q as CFDictionary, nil) == errSecSuccess { return }
        }
    }

    static func get(_ key: String) -> Data? {
        for group in [true, false] {
            var q = query(key, group: group)
            q[kSecReturnData as String] = true
            q[kSecMatchLimit as String] = kSecMatchLimitOne
            var out: AnyObject?
            if SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data { return d }
        }
        return nil
    }

    static func delete(_ key: String) {
        for group in [true, false] { SecItemDelete(query(key, group: group) as CFDictionary) }
    }
}

// MARK: - Configuration Microsoft

enum AuthConfig {
    static let redirectScheme = "msauth.com.arnaudcapdepon.prio"
    static let redirectURI = "msauth.com.arnaudcapdepon.prio://auth"
    static let scopes = "Tasks.ReadWrite User.Read offline_access"
    static let authority = "https://login.microsoftonline.com/common/oauth2/v2.0"

    static let defaultClientID = "8d4f58c6-e529-4b55-8abf-57cb70ea4278"

    static var clientID: String {
        get {
            let saved = AppGroup.defaults.string(forKey: "clientID") ?? ""
            return saved.isEmpty ? defaultClientID : saved
        }
        set { AppGroup.defaults.set(newValue.trimmingCharacters(in: .whitespacesAndNewlines), forKey: "clientID") }
    }
}

struct TokenSet: Codable {
    var accessToken: String
    var refreshToken: String
    var expiresAt: Date
    var accountName: String?
    var isFresh: Bool { expiresAt.timeIntervalSinceNow > 120 }
}

enum AuthError: LocalizedError {
    case notSignedIn, missingClientID, server(String), cancelled
    var errorDescription: String? {
        switch self {
        case .notSignedIn: return "Non connecté à Microsoft."
        case .missingClientID: return "Identifiant d'application Azure manquant (Réglages › Compte)."
        case .server(let m): return m
        case .cancelled: return "Connexion annulée."
        }
    }
}

// MARK: - Jetons OAuth (PKCE, sans SDK)

actor TokenManager {
    static let shared = TokenManager()
    private let key = "msTokens"
    private var inflight: Task<TokenSet, Error>?

    var current: TokenSet? {
        guard let d = Keychain.get(key) else { return nil }
        let dec = JSONDecoder(); dec.dateDecodingStrategy = .iso8601
        return try? dec.decode(TokenSet.self, from: d)
    }

    var isSignedIn: Bool { current != nil }

    func store(_ t: TokenSet) {
        let enc = JSONEncoder(); enc.dateEncodingStrategy = .iso8601
        if let d = try? enc.encode(t) { Keychain.set(d, for: key) }
    }

    func signOut() { Keychain.delete(key) }

    func validAccessToken(forceRefresh: Bool = false) async throws -> String {
        guard let t = current else { throw AuthError.notSignedIn }
        if t.isFresh && !forceRefresh { return t.accessToken }
        if let inflight { return try await inflight.value.accessToken }
        let task = Task { try await Self.refresh(t) }
        inflight = task
        defer { inflight = nil }
        let fresh = try await task.value
        store(fresh)
        return fresh.accessToken
    }

    // MARK: PKCE

    struct PKCE { let verifier: String; let challenge: String }

    static func makePKCE() -> PKCE {
        var bytes = [UInt8](repeating: 0, count: 48)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        let verifier = Data(bytes).base64URL
        let challenge = Data(SHA256.hash(data: Data(verifier.utf8))).base64URL
        return PKCE(verifier: verifier, challenge: challenge)
    }

    static func authorizeURL(pkce: PKCE, state: String) -> URL? {
        var c = URLComponents(string: AuthConfig.authority + "/authorize")
        c?.queryItems = [
            .init(name: "client_id", value: AuthConfig.clientID),
            .init(name: "response_type", value: "code"),
            .init(name: "redirect_uri", value: AuthConfig.redirectURI),
            .init(name: "response_mode", value: "query"),
            .init(name: "scope", value: AuthConfig.scopes),
            .init(name: "code_challenge", value: pkce.challenge),
            .init(name: "code_challenge_method", value: "S256"),
            .init(name: "state", value: state),
            .init(name: "prompt", value: "select_account"),
        ]
        return c?.url
    }

    func exchange(code: String, verifier: String) async throws -> TokenSet {
        let body: [String: String] = [
            "client_id": AuthConfig.clientID, "grant_type": "authorization_code", "code": code,
            "redirect_uri": AuthConfig.redirectURI, "code_verifier": verifier, "scope": AuthConfig.scopes,
        ]
        var set = try await Self.tokenRequest(body, fallbackRefresh: nil)
        set.accountName = await Self.fetchAccountName(accessToken: set.accessToken)
        store(set)
        return set
    }

    private static func refresh(_ t: TokenSet) async throws -> TokenSet {
        let body: [String: String] = [
            "client_id": AuthConfig.clientID, "grant_type": "refresh_token",
            "refresh_token": t.refreshToken, "scope": AuthConfig.scopes,
        ]
        var set = try await tokenRequest(body, fallbackRefresh: t.refreshToken)
        set.accountName = t.accountName
        return set
    }

    private static func tokenRequest(_ form: [String: String], fallbackRefresh: String?) async throws -> TokenSet {
        guard !AuthConfig.clientID.isEmpty else { throw AuthError.missingClientID }
        var req = URLRequest(url: URL(string: AuthConfig.authority + "/token")!)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.httpBody = form.map { "\($0.key)=\($0.value.formEncoded)" }.joined(separator: "&").data(using: .utf8)
        let (data, resp) = try await URLSession.shared.data(for: req)
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        guard (resp as? HTTPURLResponse)?.statusCode == 200, let access = json["access_token"] as? String else {
            let msg = (json["error_description"] as? String)?.components(separatedBy: "\r\n").first ?? "Échec de l'authentification Microsoft."
            throw AuthError.server(msg)
        }
        let refresh = (json["refresh_token"] as? String) ?? fallbackRefresh ?? ""
        let expires = (json["expires_in"] as? Double) ?? 3600
        return TokenSet(accessToken: access, refreshToken: refresh, expiresAt: Date().addingTimeInterval(expires))
    }

    private static func fetchAccountName(accessToken: String) async -> String? {
        var req = URLRequest(url: URL(string: "https://graph.microsoft.com/v1.0/me?$select=displayName,mail,userPrincipalName")!)
        req.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        guard let (d, _) = try? await URLSession.shared.data(for: req),
              let j = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] else { return nil }
        return (j["displayName"] as? String) ?? (j["mail"] as? String) ?? (j["userPrincipalName"] as? String)
    }
}

extension Data {
    var base64URL: String {
        base64EncodedString().replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }
}

extension String {
    var formEncoded: String {
        addingPercentEncoding(withAllowedCharacters: CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")) ?? self
    }
}
