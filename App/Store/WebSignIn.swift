import SwiftUI
import AuthenticationServices

/// Connexion Microsoft (OAuth2 + PKCE) via ASWebAuthenticationSession.
@MainActor
final class WebSignIn: NSObject, ASWebAuthenticationPresentationContextProviding {
    private var session: ASWebAuthenticationSession?

    func signIn() async throws -> String? {
        guard !AuthConfig.clientID.isEmpty else { throw AuthError.missingClientID }
        let pkce = TokenManager.makePKCE()
        let state = UUID().uuidString
        guard let url = TokenManager.authorizeURL(pkce: pkce, state: state) else { throw AuthError.server("URL de connexion invalide.") }

        let callback: URL = try await withCheckedThrowingContinuation { cont in
            let s = ASWebAuthenticationSession(url: url, callbackURLScheme: AuthConfig.redirectScheme) { url, error in
                if let url { cont.resume(returning: url) }
                else if let e = error as? ASWebAuthenticationSessionError, e.code == .canceledLogin { cont.resume(throwing: AuthError.cancelled) }
                else { cont.resume(throwing: error ?? AuthError.cancelled) }
            }
            s.presentationContextProvider = self
            s.prefersEphemeralWebBrowserSession = false
            self.session = s
            if !s.start() { cont.resume(throwing: AuthError.server("Impossible d'ouvrir la fenêtre de connexion.")) }
        }
        let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        if let err = items.first(where: { $0.name == "error_description" })?.value { throw AuthError.server(err) }
        guard items.first(where: { $0.name == "state" })?.value == state,
              let code = items.first(where: { $0.name == "code" })?.value else {
            throw AuthError.server("Réponse de connexion invalide.")
        }
        return try await TokenManager.shared.exchange(code: code, verifier: pkce.verifier).accountName
    }

    nonisolated func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        #if os(macOS)
        return MainActor.assumeIsolated { NSApplication.shared.keyWindow ?? NSApplication.shared.windows.first ?? ASPresentationAnchor() }
        #else
        return MainActor.assumeIsolated {
            UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first ?? ASPresentationAnchor()
        }
        #endif
    }
}
