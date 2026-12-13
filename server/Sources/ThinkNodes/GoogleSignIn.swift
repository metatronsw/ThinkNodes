import Crypto
import Foundation
import ThinkCore
import Vapor

/// Google-bejelentkezés: OpenID Connect, „authorization code” folyamat PKCE-vel.
///
/// A szerver csak azonosításra használja a Google-t: a visszakapott, ellenőrzött e-mail-címhez az admin által
/// előre hozzárendelt ThinkNodes-fiók tartozik (`User.google`); a Google-től új fiók nem jön létre.
/// Az ID tokent a szerver közvetlenül a Google token-végpontjától kapja TLS-en, ezért az aláírását nem
/// ellenőrzi külön (OpenID Connect Core 3.1.3.7), a tartalmát (kibocsátó, címzett, lejárat, nonce) igen.
/// A `profile` hatókör a profilkép címéért kell (`picture`): a kép a felhasználó avatarja lehet (UserPhotos.swift,
/// docs/google-avatar-plan.md); a nevet nem használjuk.
struct GoogleSignIn: Sendable {
    static let callbackPath = "/login/google/callback"

    var clientID: String
    var clientSecret: String
    /// A Google-nál regisztrált visszatérési cím, ha nem a kérés gazdanevéből kell képezni (pl. proxy mögött).
    var redirectURI: String?
    /// A hitelesítő kód beváltása ID tokenre (a tesztek lecserélik).
    var exchange: @Sendable (Request, [String: String]) async throws -> String = GoogleSignIn.exchangeAtGoogle
    /// A profilkép letöltése (a tesztek lecserélik): a kép címe (`photoAddress`) → a kép bájtjai.
    var fetchPicture: @Sendable (any Client, String) async throws -> Data = GoogleSignIn.fetchAtGoogle

    /// A Google által igazolt adatok: e-mail-cím, a fiók állandó azonosítója (`sub`) és a profilkép címe, ha van.
    struct Identity: Sendable {
        var email: String
        var subject: String?
        var picture: String?
    }

    /// `THINKNODES_GOOGLE_CLIENT_ID` és `THINKNODES_GOOGLE_CLIENT_SECRET`; ha bármelyik hiányzik, nincs Google-belépés.
    static func fromEnvironment(_ environment: [String: String] = ProcessInfo.processInfo.environment) -> GoogleSignIn? {
        func value(_ name: String) -> String? {
            let text = environment[name]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return text.isEmpty ? nil : text
        }
        guard let id = value("THINKNODES_GOOGLE_CLIENT_ID"), let secret = value("THINKNODES_GOOGLE_CLIENT_SECRET") else { return nil }
        return GoogleSignIn(clientID: id, clientSecret: secret, redirectURI: value("THINKNODES_GOOGLE_REDIRECT"))
    }

    /// Véletlen, URL-be írható titok (state, nonce, PKCE-ellenőrző).
    static func secret() -> String { base64URL(Data([UInt8].random(count: 32))) }

    func redirect(for req: Request, secure: Bool) -> String {
        if let redirectURI { return redirectURI }
        let host = req.headers.first(name: .host) ?? "localhost"
        return (secure ? "https://" : "http://") + host + Self.callbackPath
    }

    func authorizationURL(redirect: String, state: String, nonce: String, verifier: String) -> String {
        var components = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        components.queryItems = [
            .init(name: "client_id", value: clientID),
            .init(name: "redirect_uri", value: redirect),
            .init(name: "response_type", value: "code"),
            .init(name: "scope", value: "openid email profile"),
            .init(name: "state", value: state),
            .init(name: "nonce", value: nonce),
            .init(name: "code_challenge", value: Self.base64URL(Data(SHA256.hash(data: Data(verifier.utf8))))),
            .init(name: "code_challenge_method", value: "S256"),
            .init(name: "prompt", value: "select_account")
        ]
        // A „+” a lekérdezésben szóközt jelentene; az URLComponents nem kódolja.
        components.percentEncodedQuery = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return components.string!
    }

    func tokenRequest(code: String, redirect: String, verifier: String) -> [String: String] {
        ["grant_type": "authorization_code", "code": code, "client_id": clientID, "client_secret": clientSecret,
         "redirect_uri": redirect, "code_verifier": verifier]
    }

    /// Az ID token ellenőrzése; az eredmény a Google által igazolt e-mail-cím.
    func verifiedEmail(idToken: String, nonce: String, now: Date = Date()) throws -> String {
        try verifiedIdentity(idToken: idToken, nonce: nonce, now: now).email
    }

    /// Az ID token ellenőrzése: a Google által igazolt e-mail-cím és a Google-fiók állandó azonosítója (`sub`).
    func verifiedIdentity(idToken: String, nonce: String, now: Date = Date()) throws -> Identity {
        struct Claims: Decodable {
            var iss: String, aud: String, exp: Double, nonce: String?, email: String?, verified: Bool, sub: String?, picture: String?
            enum CodingKeys: String, CodingKey { case iss, aud, exp, nonce, email, verified = "email_verified", sub, picture }
            init(from decoder: any Decoder) throws {
                let values = try decoder.container(keyedBy: CodingKeys.self)
                iss = try values.decode(String.self, forKey: .iss)
                aud = try values.decode(String.self, forKey: .aud)
                exp = try values.decode(Double.self, forKey: .exp)
                nonce = try values.decodeIfPresent(String.self, forKey: .nonce)
                email = try values.decodeIfPresent(String.self, forKey: .email)
                sub = try values.decodeIfPresent(String.self, forKey: .sub)
                picture = try? values.decodeIfPresent(String.self, forKey: .picture)
                verified = (try? values.decode(Bool.self, forKey: .verified))
                    ?? ((try? values.decode(String.self, forKey: .verified)) == "true")
            }
        }
        let parts = idToken.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3, let payload = Self.decodeBase64URL(String(parts[1])),
              let claims = try? JSONDecoder().decode(Claims.self, from: payload) else {
            throw Abort(.badGateway, reason: "Google ID token: unreadable")
        }
        guard ["https://accounts.google.com", "accounts.google.com"].contains(claims.iss) else {
            throw Abort(.badGateway, reason: "Google ID token: unexpected issuer")
        }
        guard claims.aud == clientID else { throw Abort(.badGateway, reason: "Google ID token: issued for another client") }
        guard claims.exp > now.timeIntervalSince1970 else { throw Abort(.badGateway, reason: "Google ID token: expired") }
        guard claims.nonce == nonce else { throw Abort(.badGateway, reason: "Google ID token: nonce mismatch") }
        guard claims.verified, let email = claims.email, !email.isEmpty else {
            throw Abort(.badGateway, reason: "Google ID token: no verified e-mail")
        }
        return Identity(email: email.lowercased(), subject: claims.sub.flatMap { $0.isEmpty || $0.count > 255 ? nil : $0 },
                        picture: claims.picture.flatMap(Self.acceptedPicture))
    }

    /// A profilkép címe csak akkor fogadható el, ha a Google képtárhelyére mutat (https, `*.googleusercontent.com`),
    /// és nem túl hosszú; különben `nil` (a kép ilyenkor nem töltődik le).
    static func acceptedPicture(_ raw: String) -> String? {
        guard raw.utf8.count <= 1000, let components = URLComponents(string: raw), components.scheme == "https",
              components.user == nil, components.password == nil, components.port == nil,
              let host = components.host?.lowercased(), host.hasSuffix(".googleusercontent.com") else { return nil }
        return raw
    }

    /// A letöltendő kép címe: 128 képpontos, négyzetesre vágott változat (a Google a cím végén `=s96-c` alakú
    /// méretjelzést fogad; a meglévőt lecseréli).
    static func photoAddress(_ picture: String) -> String {
        var base = picture
        if let range = base.range(of: #"=[swh][0-9][0-9A-Za-z-]*$"#, options: .regularExpression) { base.removeSubrange(range) }
        return base + "=s128-c"
    }

    private static func fetchAtGoogle(_ client: any Client, _ address: String) async throws -> Data {
        let response = try await client.get(URI(string: address)) { request in request.timeout = .seconds(10) }
        guard response.status == .ok, var body = response.body else {
            throw Abort(.badGateway, reason: "Google profile picture: HTTP \(response.status.code)")
        }
        guard body.readableBytes <= UserPhotos.sizeLimit, let bytes = body.readBytes(length: body.readableBytes) else {
            throw Abort(.badGateway, reason: "Google profile picture: too large")
        }
        return Data(bytes)
    }

    private static func exchangeAtGoogle(_ req: Request, _ form: [String: String]) async throws -> String {
        struct Tokens: Content { var id_token: String }
        let response = try await req.client.post("https://oauth2.googleapis.com/token") { request in
            try request.content.encode(form, as: .urlEncodedForm)
            request.timeout = .seconds(15)
        }
        guard response.status == .ok, let tokens = try? response.content.decode(Tokens.self) else {
            throw Abort(.badGateway, reason: "Google token endpoint: HTTP \(response.status.code)")
        }
        return tokens.id_token
    }

    static func base64URL(_ data: Data) -> String {
        data.base64EncodedString().replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }

    static func decodeBase64URL(_ text: String) -> Data? {
        var value = text.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while value.count % 4 != 0 { value += "=" }
        return Data(base64Encoded: value)
    }
}
