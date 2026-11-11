import Foundation
import Testing
@testable import Elevate

/// Parte pura dell'accesso a Google: PKCE, indirizzo di consenso, ritorno e lettura dei token.
@Suite("Accesso a Google Health")
struct GoogleHealthAuthTests {
    @Test func pkceChallengeMatchesTheRFCExample() {
        // esempio dell'appendice B della RFC 7636
        #expect(GoogleHealthAuth.challenge(for: "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk")
                == "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
    }

    @Test func randomTokensAreURLSafeAndDifferent() {
        let a = GoogleHealthAuth.randomToken(), b = GoogleHealthAuth.randomToken()
        #expect(a != b)
        #expect(a.count == 43)
        #expect(a.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" })
    }

    @Test func redirectUsesTheReversedClientID() {
        #expect(GoogleHealthAuth.redirectScheme.hasPrefix("com.googleusercontent.apps."))
        #expect(GoogleHealthAuth.redirectScheme.split(separator: ".").reversed().joined(separator: ".") == GoogleHealthAuth.clientID)
        #expect(GoogleHealthAuth.redirectURI == GoogleHealthAuth.redirectScheme + ":/oauth2redirect")
    }

    @Test func authorizationURLCarriesPKCEAndNoSecret() throws {
        let url = GoogleHealthAuth.authorizationURL(state: "abc", verifier: "verificatore")
        let items = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }
        #expect(url.host == "accounts.google.com")
        #expect(value("client_id") == GoogleHealthAuth.clientID)
        #expect(value("redirect_uri") == GoogleHealthAuth.redirectURI)
        #expect(value("response_type") == "code")
        #expect(value("state") == "abc")
        #expect(value("code_challenge_method") == "S256")
        #expect(value("code_challenge") == GoogleHealthAuth.challenge(for: "verificatore"))
        #expect(value("scope")?.contains("googlehealth.sleep.readonly") == true)
        #expect(value("client_secret") == nil)
    }

    @Test func callbackGivesTheCodeOnlyWithTheSameState() throws {
        let ok = URL(string: GoogleHealthAuth.redirectURI + "?state=abc&code=4/XYZ&scope=x")!
        #expect(try GoogleHealthAuth.code(from: ok, state: "abc") == "4/XYZ")
        #expect(throws: GoogleHealthAuth.Failure.badCallback) { try GoogleHealthAuth.code(from: ok, state: "altro") }
        let noCode = URL(string: GoogleHealthAuth.redirectURI + "?state=abc")!
        #expect(throws: GoogleHealthAuth.Failure.badCallback) { try GoogleHealthAuth.code(from: noCode, state: "abc") }
        let denied = URL(string: GoogleHealthAuth.redirectURI + "?error=access_denied&state=abc")!
        #expect(throws: GoogleHealthAuth.Failure.denied("access_denied")) { try GoogleHealthAuth.code(from: denied, state: "abc") }
    }

    @Test func tokensFromTheResponse() throws {
        let now = Fixtures.now
        let first = Data(#"{"access_token":"A1","expires_in":3599,"refresh_token":"R1","scope":"x","token_type":"Bearer"}"#.utf8)
        let tokens = try GoogleHealthAuth.tokens(from: first, now: now)
        #expect(tokens == GoogleHealthAuth.Tokens(accessToken: "A1", refreshToken: "R1", expiresAt: now.addingTimeInterval(3599)))
        // al rinnovo Google non rimanda il refresh token: resta quello di prima
        let renewed = Data(#"{"access_token":"A2","expires_in":3599,"token_type":"Bearer"}"#.utf8)
        #expect(try GoogleHealthAuth.tokens(from: renewed, now: now, keeping: "R1").refreshToken == "R1")
    }
}
