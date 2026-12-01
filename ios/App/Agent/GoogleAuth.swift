import AuthenticationServices
import CryptoKit
import Foundation
import UIKit

/// Signs in to the user's own Google account (Gmail and Drive) with OAuth + PKCE.
/// Uses an iOS OAuth client ID that the user creates for free in Google Cloud; no secret,
/// no server, and the refresh token stays in the iPhone Keychain.
final class GoogleAuth: NSObject, ASWebAuthenticationPresentationContextProviding {
    static let shared = GoogleAuth()

    static let scopes = [
        "https://www.googleapis.com/auth/gmail.readonly",
        "https://www.googleapis.com/auth/gmail.compose",
        "https://www.googleapis.com/auth/drive.readonly",
    ]

    enum AuthError: LocalizedError {
        case noClientID, cancelled, failed(String)
        var errorDescription: String? {
            switch self {
            case .noClientID: return "Add your Google client ID in Settings first."
            case .cancelled: return "Google sign-in was cancelled."
            case .failed(let why): return "Google sign-in failed: \(why)"
            }
        }
    }

    private var webSession: ASWebAuthenticationSession?
    private var accessToken: String?
    private var expiry = Date.distantPast

    var clientID: String {
        (UserDefaults.standard.string(forKey: "googleClientID") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var isSignedIn: Bool { Keychain.get("google_refresh") != nil }

    /// "123-abc.apps.googleusercontent.com" -> "com.googleusercontent.apps.123-abc"
    private var scheme: String {
        "com.googleusercontent.apps." + clientID.replacingOccurrences(of: ".apps.googleusercontent.com", with: "")
    }
    private var redirectURI: String { scheme + ":/oauth2redirect" }

    @MainActor
    func signIn() async throws {
        guard !clientID.isEmpty else { throw AuthError.noClientID }
        let verifier = Self.randomVerifier()
        let challenge = Self.base64url(Data(SHA256.hash(data: Data(verifier.utf8))))
        var c = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        c.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: Self.scopes.joined(separator: " ")),
            URLQueryItem(name: "code_challenge", value: challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "access_type", value: "offline"),
            URLQueryItem(name: "prompt", value: "consent"),
        ]
        let callback: URL = try await withCheckedThrowingContinuation { cont in
            let session = ASWebAuthenticationSession(url: c.url!, callbackURLScheme: scheme) { url, error in
                if let url = url {
                    cont.resume(returning: url)
                } else if let e = error as? ASWebAuthenticationSessionError, e.code == .canceledLogin {
                    cont.resume(throwing: AuthError.cancelled)
                } else {
                    cont.resume(throwing: AuthError.failed(error?.localizedDescription ?? "no response"))
                }
            }
            session.presentationContextProvider = self
            session.prefersEphemeralWebBrowserSession = false
            webSession = session
            if !session.start() { cont.resume(throwing: AuthError.failed("could not open the sign-in page")) }
        }
        guard let code = URLComponents(url: callback, resolvingAgainstBaseURL: false)?
            .queryItems?.first(where: { $0.name == "code" })?.value else {
            throw AuthError.failed("Google did not return a code")
        }
        let json = try await tokenRequest([
            "code": code, "client_id": clientID, "redirect_uri": redirectURI,
            "code_verifier": verifier, "grant_type": "authorization_code",
        ])
        if let refresh = json["refresh_token"] as? String { Keychain.set(refresh, for: "google_refresh") }
        store(json)
    }

    func signOut() {
        Keychain.set("", for: "google_refresh")
        accessToken = nil
        expiry = .distantPast
    }

    /// A valid access token, refreshed when needed.
    func token() async throws -> String {
        if let t = accessToken, Date() < expiry { return t }
        guard let refresh = Keychain.get("google_refresh"), !clientID.isEmpty else {
            throw AuthError.failed("not signed in to Google. Open Settings > Google and sign in.")
        }
        let json = try await tokenRequest([
            "refresh_token": refresh, "client_id": clientID, "grant_type": "refresh_token",
        ])
        store(json)
        guard let t = accessToken else { throw AuthError.failed("no access token") }
        return t
    }

    private func store(_ json: [String: Any]) {
        accessToken = json["access_token"] as? String
        let seconds = json["expires_in"] as? Double ?? 3000
        expiry = Date().addingTimeInterval(seconds - 120)
    }

    private func tokenRequest(_ form: [String: String]) async throws -> [String: Any] {
        var r = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!)
        r.httpMethod = "POST"
        r.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        r.httpBody = form.map { "\($0.key)=\(Self.formEncode($0.value))" }.joined(separator: "&").data(using: .utf8)
        let (data, response) = try await URLSession.shared.data(for: r)
        let json = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            let why = (json["error_description"] as? String) ?? (json["error"] as? String) ?? "HTTP error"
            if (json["error"] as? String) == "invalid_grant" { Keychain.set("", for: "google_refresh") }
            throw AuthError.failed(why)
        }
        return json
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.keyWindow }
            .first ?? ASPresentationAnchor()
    }

    private static func randomVerifier() -> String {
        var bytes = [UInt8](repeating: 0, count: 48)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return base64url(Data(bytes))
    }

    static func base64url(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    static func formEncode(_ s: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return s.addingPercentEncoding(withAllowedCharacters: allowed) ?? s
    }
}
