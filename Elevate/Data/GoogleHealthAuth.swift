import CryptoKit
import Foundation
import Security

/// Accesso OAuth alla Google Health API da un client di tipo iOS: niente segreto nell'app, lo scambio del
/// codice è protetto da PKCE e il ritorno all'app passa dallo schema con il Client ID rovesciato.
enum GoogleHealthAuth {
    /// Client OAuth di tipo iOS del progetto Google Cloud (identificativo pubblico, non un segreto).
    static let clientID = "811412639673-4n0ht9bhthf123vu74e4v08bmrk4scu7.apps.googleusercontent.com"
    static let scopes = [
        "https://www.googleapis.com/auth/googlehealth.sleep.readonly",
        "https://www.googleapis.com/auth/googlehealth.health_metrics_and_measurements.readonly",
    ]
    static let tokenURL = URL(string: "https://oauth2.googleapis.com/token")!
    static let identityURL = URL(string: "https://health.googleapis.com/v4/users/me/identity")!

    /// "com.googleusercontent.apps.<id>": lo schema a cui Google rimanda dopo il consenso.
    static var redirectScheme: String { clientID.split(separator: ".").reversed().joined(separator: ".") }
    static var redirectURI: String { redirectScheme + ":/oauth2redirect" }

    enum Failure: LocalizedError, Equatable {
        case denied(String)
        case badCallback
        case http(Int, String)
        case notLinked
        case notConnected

        var errorDescription: String? {
            switch self {
            case .denied(let reason): return "Google ha rifiutato l'accesso (\(reason))."
            case .badCallback: return "Risposta di Google non valida."
            case .http(let code, let body): return "Errore \(code) da Google: \(body)"
            case .notLinked: return "L'account non è collegato a Google Health: entra con questo account nell'app Google Health."
            case .notConnected: return "Accesso a Google non fatto o scaduto: collega di nuovo."
            }
        }
    }

    // MARK: Richiesta di consenso (parte pura)

    /// Stringa casuale adatta a `state` e al verificatore PKCE (43 caratteri base64url).
    static func randomToken() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return base64URL(Data(bytes))
    }

    static func base64URL(_ data: Data) -> String {
        data.base64EncodedString().replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }

    /// Sfida PKCE (S256): Google la confronta con il verificatore mandato allo scambio del codice.
    static func challenge(for verifier: String) -> String {
        base64URL(Data(SHA256.hash(data: Data(verifier.utf8))))
    }

    static func authorizationURL(state: String, verifier: String) -> URL {
        var components = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        components.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: scopes.joined(separator: " ")),
            URLQueryItem(name: "code_challenge", value: challenge(for: verifier)),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "state", value: state),
        ]
        return components.url!
    }

    /// Codice di autorizzazione dall'indirizzo di ritorno; `state` deve essere quello della richiesta.
    static func code(from callback: URL, state: String) throws -> String {
        let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }
        if let error = value("error") { throw Failure.denied(error) }
        guard value("state") == state, let code = value("code"), !code.isEmpty else { throw Failure.badCallback }
        return code
    }

    // MARK: Token

    struct Tokens: Codable, Equatable {
        var accessToken: String
        var refreshToken: String?
        var expiresAt: Date
    }

    private struct TokenResponse: Decodable {
        let access_token: String
        let refresh_token: String?
        let expires_in: Double
    }

    /// Token dalla risposta di Google; al rinnovo il refresh token non torna e si tiene quello di prima.
    static func tokens(from data: Data, now: Date = .now, keeping previous: String? = nil) throws -> Tokens {
        let response = try JSONDecoder().decode(TokenResponse.self, from: data)
        return Tokens(accessToken: response.access_token, refreshToken: response.refresh_token ?? previous,
                      expiresAt: now.addingTimeInterval(response.expires_in))
    }

    private static func postForm(_ fields: [String: String]) async throws -> Data {
        var request = URLRequest(url: tokenURL)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        var form = URLComponents()
        form.queryItems = fields.map { URLQueryItem(name: $0.key, value: $0.value) }
        request.httpBody = Data((form.percentEncodedQuery ?? "").utf8)
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw Failure.http(status, String(decoding: data.prefix(300), as: UTF8.self)) }
        return data
    }

    static func exchange(code: String, verifier: String) async throws -> Tokens {
        let data = try await postForm(["client_id": clientID, "code": code, "code_verifier": verifier,
                                       "redirect_uri": redirectURI, "grant_type": "authorization_code"])
        return try tokens(from: data)
    }

    /// Token di accesso valido: quello salvato, rinnovato se manca meno di un minuto alla scadenza.
    static func accessToken() async throws -> String {
        guard let saved = GoogleHealthKeychain.load() else { throw Failure.notConnected }
        if saved.expiresAt.timeIntervalSinceNow > 60 { return saved.accessToken }
        guard let refresh = saved.refreshToken else { throw Failure.notConnected }
        do {
            let data = try await postForm(["client_id": clientID, "refresh_token": refresh, "grant_type": "refresh_token"])
            let fresh = try tokens(from: data, keeping: refresh)
            GoogleHealthKeychain.save(fresh)
            return fresh.accessToken
        } catch Failure.http(400, _) {
            // invalid_grant: in modalità Testing il refresh token scade dopo 7 giorni
            throw Failure.notConnected
        }
    }

    /// Verifica che l'accesso funzioni e che l'account sia collegato a Google Health.
    static func checkIdentity() async throws {
        var request = URLRequest(url: identityURL)
        request.setValue("Bearer " + (try await accessToken()), forHTTPHeaderField: "Authorization")
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        let body = String(decoding: data.prefix(300), as: UTF8.self)
        if body.contains("ACCOUNT_NOT_LINKED") { throw Failure.notLinked }
        guard status == 200 else { throw Failure.http(status, body) }
    }
}

/// I token di Google stanno nel Portachiavi (cifrati, solo su questo dispositivo), non nelle impostazioni.
enum GoogleHealthKeychain {
    private static let base: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "it.solaroli.elevate.google-health",
        kSecAttrAccount as String: "tokens",
    ]

    static func save(_ tokens: GoogleHealthAuth.Tokens) {
        guard let data = try? JSONEncoder().encode(tokens) else { return }
        SecItemDelete(base as CFDictionary)
        var item = base
        item[kSecValueData as String] = data
        // leggibile anche in background dopo il primo sblocco, mai copiato su altri dispositivi
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(item as CFDictionary, nil)
    }

    static func load() -> GoogleHealthAuth.Tokens? {
        var query = base
        query[kSecReturnData as String] = true
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return try? JSONDecoder().decode(GoogleHealthAuth.Tokens.self, from: data)
    }

    static func delete() { SecItemDelete(base as CFDictionary) }
}
