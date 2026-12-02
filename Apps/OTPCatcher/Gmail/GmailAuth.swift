import AppKit
import CryptoKit
import Foundation
import OTPCatcherCore
import Security

actor GmailAuth {
    enum AuthError: LocalizedError {
        case missingClient
        case missingRefreshToken
        case stateMismatch
        case denied(String)
        case http(Int, String)
        case noToken

        var errorDescription: String? {
            switch self {
            case .missingClient:
                return "Paste your Google OAuth client ID and secret in Settings first."
            case .missingRefreshToken:
                return "Gmail is not connected."
            case .stateMismatch:
                return "OAuth state mismatch. Try connecting again."
            case .denied(let message):
                return "Google denied access: \(message)"
            case .http(let code, let body):
                return "Token request failed (\(code)): \(body)"
            case .noToken:
                return "Google did not return an access token."
            }
        }
    }

    private struct TokenResponse: Decodable {
        var accessToken: String
        var refreshToken: String?
        var expiresIn: Int
        var tokenType: String?

        enum CodingKeys: String, CodingKey {
            case accessToken = "access_token"
            case refreshToken = "refresh_token"
            case expiresIn = "expires_in"
            case tokenType = "token_type"
        }
    }

    private let clientIDKey = "gmail.client_id"
    private let clientSecretKey = "gmail.client_secret"
    private let refreshTokenKey = "gmail.refresh_token"

    private var accessToken: String?
    private var accessExpiry: Date = .distantPast
    private var cachedClientID: String?
    private var cachedClientSecret: String?
    private var cachedRefreshToken: String?
    private var secretsLoaded = false

    /// One Keychain pass at launch. Polling uses these cached values only.
    func prepare() {
        guard !secretsLoaded else { return }
        KeychainStore.preload([clientIDKey, clientSecretKey, refreshTokenKey])
        cachedClientID = KeychainStore.get(clientIDKey)
        cachedClientSecret = KeychainStore.get(clientSecretKey)
        cachedRefreshToken = KeychainStore.get(refreshTokenKey)
        secretsLoaded = true
    }

    func clientID() -> String? {
        if !secretsLoaded { prepare() }
        return cachedClientID
    }

    func clientSecret() -> String? {
        if !secretsLoaded { prepare() }
        return cachedClientSecret
    }

    func hasRefreshToken() -> Bool {
        if !secretsLoaded { prepare() }
        return cachedRefreshToken != nil
    }

    func saveClient(id: String, secret: String) throws {
        let trimmedID = id.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedSecret = secret.trimmingCharacters(in: .whitespacesAndNewlines)
        try KeychainStore.set(trimmedID, account: clientIDKey)
        try KeychainStore.set(trimmedSecret, account: clientSecretKey)
        cachedClientID = trimmedID
        cachedClientSecret = trimmedSecret
        secretsLoaded = true
    }

    func importClientJSON(_ data: Data) throws {
        struct Wrapper: Decodable {
            struct Installed: Decodable {
                var clientID: String
                var clientSecret: String
                enum CodingKeys: String, CodingKey {
                    case clientID = "client_id"
                    case clientSecret = "client_secret"
                }
            }
            var installed: Installed?
            var web: Installed?
        }
        let decoded = try JSONDecoder().decode(Wrapper.self, from: data)
        guard let installed = decoded.installed ?? decoded.web else {
            throw AuthError.missingClient
        }
        try saveClient(id: installed.clientID, secret: installed.clientSecret)
    }

    func disconnect() {
        accessToken = nil
        accessExpiry = .distantPast
        cachedRefreshToken = nil
        KeychainStore.delete(refreshTokenKey)
    }

    func validAccessToken() async throws -> String {
        if let accessToken, accessExpiry.timeIntervalSinceNow > 60 {
            return accessToken
        }
        return try await refreshAccessToken()
    }

    func signIn() async throws {
        guard let clientID = clientID(), let clientSecret = clientSecret(),
              !clientID.isEmpty, !clientSecret.isEmpty
        else { throw AuthError.missingClient }

        let server = LoopbackHTTPServer()
        let port = try await server.start()
        let redirect = "http://127.0.0.1:\(port)/oauth/callback"
        let state = randomURLSafe(32)
        let verifier = randomURLSafe(64)
        let challenge = pkceChallenge(verifier)

        var components = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        components.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "redirect_uri", value: redirect),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: "https://www.googleapis.com/auth/gmail.readonly"),
            URLQueryItem(name: "access_type", value: "offline"),
            URLQueryItem(name: "prompt", value: "consent"),
            URLQueryItem(name: "code_challenge", value: challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "login_hint", value: "luis.cielak@gmail.com"),
        ]
        guard let url = components.url else { throw AuthError.missingClient }

        await MainActor.run {
            _ = NSWorkspace.shared.open(url)
        }

        let callback: LoopbackHTTPServer.Callback
        do {
            callback = try await server.waitForCallback()
            server.stop()
        } catch {
            server.stop()
            throw error
        }

        if let error = callback.error {
            throw AuthError.denied(error)
        }
        guard callback.state == state else { throw AuthError.stateMismatch }
        guard let code = callback.code else { throw AuthError.noToken }

        let tokens = try await exchange(
            code: code,
            redirect: redirect,
            verifier: verifier,
            clientID: clientID,
            clientSecret: clientSecret
        )
        accessToken = tokens.accessToken
        accessExpiry = Date().addingTimeInterval(TimeInterval(tokens.expiresIn))
        if let refresh = tokens.refreshToken, !refresh.isEmpty {
            try KeychainStore.set(refresh, account: refreshTokenKey)
            cachedRefreshToken = refresh
        } else if cachedRefreshToken == nil, KeychainStore.get(refreshTokenKey) == nil {
            throw AuthError.noToken
        }
    }

    private func refreshAccessToken() async throws -> String {
        if !secretsLoaded { prepare() }
        guard let clientID = cachedClientID, let clientSecret = cachedClientSecret else {
            throw AuthError.missingClient
        }
        guard let refresh = cachedRefreshToken else {
            throw AuthError.missingRefreshToken
        }
        var request = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = form([
            "client_id": clientID,
            "client_secret": clientSecret,
            "refresh_token": refresh,
            "grant_type": "refresh_token",
        ])
        let (data, response) = try await URLSession.shared.data(for: request)
        try throwIfNeeded(data: data, response: response)
        let tokens = try JSONDecoder().decode(TokenResponse.self, from: data)
        accessToken = tokens.accessToken
        accessExpiry = Date().addingTimeInterval(TimeInterval(tokens.expiresIn))
        return tokens.accessToken
    }

    private func exchange(
        code: String,
        redirect: String,
        verifier: String,
        clientID: String,
        clientSecret: String
    ) async throws -> TokenResponse {
        var request = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = form([
            "code": code,
            "client_id": clientID,
            "client_secret": clientSecret,
            "redirect_uri": redirect,
            "grant_type": "authorization_code",
            "code_verifier": verifier,
        ])
        let (data, response) = try await URLSession.shared.data(for: request)
        try throwIfNeeded(data: data, response: response)
        return try JSONDecoder().decode(TokenResponse.self, from: data)
    }

    private func throwIfNeeded(data: Data, response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse else { return }
        guard (200..<300).contains(http.statusCode) else {
            let body = String(data: data, encoding: .utf8) ?? ""
            throw AuthError.http(http.statusCode, body)
        }
    }

    private func form(_ fields: [String: String]) -> Data {
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: ":#[]@!$&'()*+,;=")
        let query = fields.map { key, value in
            let escaped = value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
            return "\(key)=\(escaped)"
        }.joined(separator: "&")
        return Data(query.utf8)
    }

    private func randomURLSafe(_ bytes: Int) -> String {
        var buffer = [UInt8](repeating: 0, count: bytes)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes, &buffer)
        return Data(buffer).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private func pkceChallenge(_ verifier: String) -> String {
        let hash = SHA256.hash(data: Data(verifier.utf8))
        return Data(hash).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
