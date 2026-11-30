import Foundation
import ThinkCore
import ThinkTrack
import NIOSSL
import Vapor

@main
enum ThinkNodes {
    static func main() async {
        // Lezárt csőbe (pl. a korán kilépő rsvg-convert bemenetére, PreviewRaster) írva a rendszer SIGPIPE-ot küld, ami
        // alapból leállítja a szervert; figyelmen kívül hagyva az írás hibával tér vissza.
        signal(SIGPIPE, SIG_IGN)
        do {
            try await run()
        } catch {
            let description = (error as? any AbortError)?.reason ?? String(describing: error)
            FileHandle.standardError.write(Data(("thinknodes: " + description + "\n").utf8))
            exit(EXIT_FAILURE)
        }
    }

    private static func run() async throws {
        let options: LaunchOptions
        do {
            options = try LaunchOptions.parse(Array(CommandLine.arguments.dropFirst()))
        } catch let problem as LaunchOptions.Problem {
            throw Abort(.badRequest, reason: problem.description)
        }
        if options.command == .help {
            print(LaunchOptions.help)
            return
        }
        // A relatív alapértékek (Public, ../projects, .thinknodes-tls) a szerver mappájához képest értendők.
        ServerFolder.enter()
        let dataFolder = URL(fileURLWithPath: options.project, isDirectory: true)
        warnIfNewDataFolder(dataFolder)
        let store = try WorksheetStore(root: dataFolder, testMode: options.test)
        if case let .user(name, role) = options.command {
            try addUser(name: name, role: role, store: store)
            return
        }

        let port = options.effectivePort
        let addresses = NetworkAddresses.list(bindHost: options.effectiveHost)
        var tls: TLSConfiguration?
        if !options.http {
            let certificate: String, key: String
            if let own = options.tlsCertificate, let ownKey = options.tlsKey {
                (certificate, key) = (own, ownKey)
            } else {
                let files = try LANCertificate.prepare(directory: options.tlsDirectory, addresses: addresses)
                (certificate, key) = (files.certificate, files.key)
                print("Trust this root certificate on client devices: \(files.authority)")
            }
            let chain = try NIOSSLCertificate.fromPEMFile(certificate)
            guard !chain.isEmpty else { throw Abort(.internalServerError, reason: "Empty TLS certificate chain: \(certificate)") }
            let configuration = TLSConfiguration.makeServerConfiguration(
                certificateChain: chain.map { .certificate($0) },
                privateKey: .privateKey(try NIOSSLPrivateKey(file: key, format: .pem))
            )
            _ = try NIOSSLContext(configuration: configuration)
            tls = configuration
        }
        print("Data folder: \(store.dataDirectoryPath)")
        if options.test {
            print("Test mode: every connecting browser gets admin rights.")
            if options.exposedTestMode {
                print("WARNING: test mode listens on \(options.effectiveHost): every device on the network gets admin rights.")
            }
        } else if try store.allUsers().isEmpty {
            // Új (üres) adatmappa: a korábbi fiókok a régi mappa .settings.json fájljában maradtak.
            let scheme = options.http ? "http" : "https"
            print("""
                No accounts in this data folder yet, so nobody can sign in. Create the first admin with
                  ./run.sh user NAME admin --project:\(store.dataDirectoryPath)
                or open \(scheme)://localhost:\(port)/admin in a browser on this machine.
                """)
        }
        let google = options.test ? nil : GoogleSignIn.fromEnvironment()
        if google != nil { print("Google sign-in: enabled (callback path \(GoogleSignIn.callbackPath))") }
        for address in addresses {
            print("\(options.http ? "HTTP" : "HTTPS"): \(NetworkAddresses.url(scheme: options.http ? "http" : "https", address: address, port: port))")
        }

        let command = [CommandLine.arguments[0], "serve", "--hostname", options.effectiveHost, "--port", String(port)] + options.vapor
        var environment = try Environment.detect(arguments: command)
        try LoggingSystem.bootstrap(from: &environment)
        let app = try await Application.make(environment)
        do {
            app.http.server.configuration.tlsConfiguration = tls
            // Tömörített válaszok a szöveges típusokra (HTML, JS, CSS, JSON, SVG): a szerkesztő első betöltése
            // tömörítés nélkül kb. 1 MB; a képek és más, eleve tömörített fájlok változatlanul mennek.
            app.http.server.configuration.responseCompression = .enabledForCompressibleTypes
            store.cleanPackageStaging(all: true)
            configure(app, store: store, secureCookies: options.secureCookies ? true : nil, motionRate: options.rate, google: google)
            try await app.execute()
        } catch {
            try await app.asyncShutdown()
            throw error
        }
        try await app.asyncShutdown()
    }

    /// A nem létező adatmappát a tároló csendben létrehozza; egy elírt `--project:` így üres mappát nyitna
    /// (fiókok és projektek nélkül). Indításkor ezt jelezzük, és megmutatjuk a közelben lévő valódi adatmappákat.
    private static func warnIfNewDataFolder(_ folder: URL) {
        let files = FileManager.default
        var isDirectory: ObjCBool = false
        guard !files.fileExists(atPath: folder.path, isDirectory: &isDirectory) else { return }
        print("Data folder does not exist yet, creating a new, empty one: \(folder.path)")
        // Testvérmappák, amelyekben már van .settings.json (pl. ThinkProject helyett ThinkProjects).
        let parent = folder.deletingLastPathComponent()
        let siblings = ((try? files.contentsOfDirectory(at: parent, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? [])
            .filter { files.fileExists(atPath: $0.appendingPathComponent(".settings.json").path) }
            .map(\.path).sorted()
        if !siblings.isEmpty {
            print("Existing ThinkNodes data folders next to it (did you mean one of these?):")
            siblings.forEach { print("  \($0)") }
        }
    }

    private static func addUser(name: String, role rawRole: String, store: WorksheetStore) throws {
        guard validUserName(name), let role = Role(rawValue: rawRole),
              let password = readLine(), (8...72).contains(password.utf8.count) else {
            throw Abort(.badRequest, reason: "Usage: thinknodes user NAME admin|editor|guest (password on stdin, 8-72 bytes).")
        }
        let hash = try Bcrypt.hash(password)
        try store.setUser(name: name, role: role, passwordHash: hash)
        print("Account saved: \(name) (\(role.rawValue)) in \(store.dataDirectoryPath)")
    }
}

private struct LoginForm: Content {
    var name: String
    var password: String
    var csrf: String
    var next: String?
}

private struct MarkdownForm: Content {
    var text: String
    /// A sima sortörés új sor (a lap leírása, a doboz szövege); nélküle a GitHub fájlnézetének szabálya (.md fájldoboz).
    var breaks: Bool?
}

/// Kötegelt GitHub-nézet (a Log bejegyzései és hozzászólásai): `breaks` = a sima sortörés új sor.
private struct GitHubMarkdownRequest: Content {
    var sources: [String]
    var breaks: Bool?
}

private struct GitHubMarkdownResponse: Content {
    var html: [String]
}

private struct CanvasMarkdownRequest: Content {
    var sources: [String]
}

private struct CanvasMarkdownResponse: Content {
    var blocks: [[MarkdownBlock]]
}

struct SessionInfo: Sendable {
    var user: User?
    var csrf: String?
    var unlocks: Set<String> = []

    func editor() throws -> User {
        guard let user else { throw Abort(.unauthorized, reason: "A szerkesztéshez jelentkezz be.") }
        return user
    }
}

private func authenticatedUser(_ data: SessionData, store: WorksheetStore) throws -> User? {
    if store.testMode, let name = data["tester"], isTesterName(name) {
        let settings = try store.settings()
        var tester = User(name: name, role: .admin, passwordHash: "", avatar: settings.preferences?[name]?.avatar)
        tester.color = settings.color(for: name)
        tester.adminMessages = try store.adminMessages().reduce(0) { $0 + $1.count }
        return tester
    }
    guard let name = data["user"], var user = try store.user(named: name),
          data["credential"] == user.passwordHash else { return nil }
    // Google-lal indult munkamenet: csak addig él, amíg ugyanaz a Google-fiók tartozik a felhasználóhoz.
    if let google = data["google"], google != user.google { return nil }
    // Adminnak: a fejléc jelvénye (hány jelzés vár).
    if user.role == .admin { user.adminMessages = try store.adminMessages().reduce(0) { $0 + $1.count } }
    return user
}

private func documentUnlocks(_ data: SessionData) -> Set<String> {
    Set((data["document-unlocks"] ?? "").split(separator: "\n").map(String.init))
}

func session(_ req: Request, store: WorksheetStore) throws -> SessionInfo {
    guard req.hasSession, let user = try authenticatedUser(req.session.data, store: store) else {
        if req.hasSession && req.session.data["user"] != nil { req.session.data = .init() }
        if store.testMode {
            let name = store.nextTester()
            req.session.data["tester"] = name
            return SessionInfo(user: User(name: name, role: .admin, passwordHash: ""), csrf: token(req))
        }
        return SessionInfo(user: nil, csrf: nil, unlocks: req.hasSession ? documentUnlocks(req.session.data) : [])
    }
    return SessionInfo(user: user, csrf: token(req), unlocks: documentUnlocks(req.session.data))
}

private func token(_ req: Request) -> String {
    if let existing = req.session.data["csrf"] { return existing }
    let value = UUID().uuidString + UUID().uuidString
    req.session.data["csrf"] = value
    return value
}

func verify(_ req: Request, token submitted: String?) throws {
    guard let submitted, submitted == req.session.data["csrf"] else {
        throw Abort(.forbidden, reason: "A munkamenet megváltozott. Nyisd meg újra a lapot.")
    }
}

/// JSON-válasz ISO 8601 dátumokkal, gyorsítótár nélkül (csevegés). Fájlszintű függvény: helyi `@Sendable` függvényként a
/// generikus típus elfogása Swift 6.3-tól figyelmeztetést ad.
private func chatResponse<T: Encodable>(_ value: T) throws -> Response {
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    let result = Response(headers: ["Content-Type": "application/json; charset=utf-8", "Cache-Control": "no-store"])
    result.body = .init(data: try encoder.encode(value))
    return result
}

private func redirect(_ destination: String) -> Response {
    Response(status: .seeOther, headers: ["Location": destination, "Cache-Control": "no-store"])
}

private func worksheetPath(_ raw: String) throws -> WorksheetPath {
    let value = raw.hasPrefix("/") ? raw.dropFirst() : raw[...]
    let parts = value.split(separator: "/", omittingEmptySubsequences: false).map {
        String($0).removingPercentEncoding ?? String($0)
    }
    return try WorksheetPath(parts)
}

private func safeNext(_ value: String?) -> String {
    guard let value, value.hasPrefix("/") else { return "/" }
    if value == "/admin" { return value }
    if let presentation = (try? WebPresentationRequest.candidates(value))?.first { return presentation.url }
    if value.hasPrefix("/edit/"), let path = try? worksheetPath(String(value.dropFirst(6))) {
        return "/edit/" + path.url
    }
    guard let path = try? worksheetPath(value) else { return "/" }
    return "/" + path.url
}

private func signIn(_ req: Request, user: User, google: String? = nil) async throws {
    if let oldID = req.session.id {
        try await req.application.sessions.driver.deleteSession(oldID, for: req).get()
        req.session.id = nil
    }
    req.session.data = .init()
    req.session.data["user"] = user.name
    req.session.data["credential"] = user.passwordHash
    req.session.data["google"] = google
    _ = token(req)
}

private let statusUpdatesScript = #"<script type="module" src="/status-updates.js"></script>"#

private func loginPage(_ req: Request, next: String, message: String? = nil, noAccounts: Bool = false,
                       google: Bool = false, updates: PageUpdates.Subscription? = nil) -> Response {
    let googleLogin = !google ? "" : """
        <div class="stack panel google-login">
          <a class="button" href="/login/google?next=\(encodeQuery(next))">\(uiIcon("login"))Belépés Google-fiókkal</a>
        </div>
        """
    let problem = message.map { "<p class=\"error\" role=\"alert\">\(escaped($0))</p>" } ?? ""
    // Üres adatmappa (pl. új --project:): senki nem tud belépni, amíg nincs fiók.
    let setup = !noAccounts ? "" : localSetup(req)
        ? "<p class=\"error\" role=\"status\">Ebben az adatmappában még nincs felhasználói fiók. Az első adminisztrátort az <a href=\"/admin\">Adminisztráció</a> oldalon hozhatod létre.</p>"
        : "<p class=\"error\" role=\"status\">Ebben az adatmappában még nincs felhasználói fiók. Az első adminisztrátort a szervergépen hozhatod létre: helyi böngészőből az /admin oldalon, vagy a <code>./run.sh user NÉV admin</code> paranccsal.</p>"
    return htmlPage(title: "Bejelentkezés", body: """
        \(siteHeader(user: nil, csrf: nil))
        <main class="shell narrow" data-page-status="login" data-watch-next="\(escaped(next))">
          <h1>Bejelentkezés</h1>
          \(setup)
          \(problem)
          <form method="post" action="/login" class="stack panel">
            \(csrfInput(token(req)))
            <input type="hidden" name="next" value="\(escaped(next))">
            <label>Felhasználónév<input name="name" autocomplete="username" required autofocus></label>
            <label>Jelszó<input name="password" type="password" autocomplete="current-password" required></label>
            <button class="button primary" type="submit">\(uiIcon("login"))Belépés</button>
          </form>
          \(googleLogin)
        </main>
        \(updates == nil ? "" : statusUpdatesScript)
        """, updates: updates)
}

/// Hozzáférés-kérés oldala: ismeretlen, de a Google által igazolt címmel belépett látogatónak.
private func accessRequestPage(_ req: Request, email: String, state: AccessRequestState, message: String? = nil,
                               name: String? = nil) -> Response {
    let problem = message.map { "<p class=\"error\" role=\"alert\">\(escaped($0))</p>" } ?? ""
    // Javasolt felhasználónév az e-mail-cím elejéből (betű, szám, kötőjel; legfeljebb 12 karakter).
    let local = email.split(separator: "@").first.map(String.init) ?? ""
    let suggested = String(String(local.map { $0.isASCII && ($0.isLetter || $0.isNumber) ? $0 : "-" })
        .split(separator: "-").joined(separator: "-").prefix(userNameLimit)).trimmingCharacters(in: CharacterSet(charactersIn: "-"))
    let body: String
    switch state {
    case .pending(let request):
        body = "<p role=\"status\">A kérelmed (<strong>\(escaped(request.name))</strong>) elbírálásra vár. Ha az adminisztrátor jóváhagyta, a <a href=\"/login/google\">Google-fiókoddal</a> tudsz belépni.</p>"
    case .rejected:
        body = "<p class=\"error\" role=\"status\">A kérelmedet az adminisztrátor elutasította.</p>"
    case .closed:
        body = "<p class=\"error\" role=\"status\">Ezzel a Google-fiókkal nem kérhető hozzáférés.</p>"
    case .open:
        body = """
            <p>Ehhez a Google-fiókhoz még nem tartozik ThinkNodes-fiók. Kérhetsz hozzáférést; az adminisztrátor jóváhagyása után a Google-fiókoddal tudsz belépni.</p>
            <form method="post" action="/login/request" class="stack panel">
              \(csrfInput(token(req)))
              <label>Kért felhasználónév<input name="name" pattern="[A-Za-z0-9-]+" maxlength="\(userNameLimit)" value="\(escaped(name ?? suggested))" required autofocus></label>
              <button class="button primary" type="submit">\(uiIcon("login"))Hozzáférés kérése</button>
            </form>
            """
    }
    return htmlPage(title: "Hozzáférés kérése", body: """
        \(siteHeader(user: nil, csrf: nil))
        <main class="shell narrow" data-page-status="access-request">
          <h1>Hozzáférés kérése</h1>
          <p class="muted">Google-fiók: \(escaped(email))</p>
          \(problem)
          \(body)
          <p><a href="/login">Vissza a bejelentkezéshez</a></p>
        </main>
        """)
}

private func missingPage(_ identity: SessionInfo, updates: PageUpdates.Subscription? = nil) -> Response {
    let account = identity.user?.role == .guest ? ""
        : identity.user == nil ? "<p><a href=\"/login\">Jelentkezz be</a> új oldal létrehozásához. Ha még nincs fiókod, kérj regisztrációt az adminisztrátortól.</p>"
        : "<p>A főoldalon az Új projekt gombbal hozhatsz létre oldalt.</p>"
    let page = htmlPage(title: "Az oldal nem létezik", body: """
        <main class="shell narrow" data-page-status="missing">
          <h1>Ez az oldal nem létezik</h1>
          <p><a href="/">Vissza a főoldalra</a></p>
          \(account)
        </main>
        \(updates == nil ? "" : statusUpdatesScript)
        """, updates: updates)
    page.status = .notFound
    return page
}

private func accessDeniedPage(_ identity: SessionInfo, updates: PageUpdates.Subscription) -> Response {
    let page = htmlPage(title: "Hozzáférés szükséges", body: """
        \(siteHeader(user: identity.user, csrf: identity.csrf))
        <main class="shell narrow" data-page-status="denied">
          <h1>Hozzáférés szükséges</h1>
          <p><a href="/">Vissza a főoldalra</a></p>
        </main>
        \(statusUpdatesScript)
        """, updates: updates)
    page.status = .forbidden
    return page
}

func configure(_ application: Application, store: WorksheetStore, secureCookies: Bool? = nil, motionRate rate: Int = 33,
               google: GoogleSignIn? = nil, passwordAttempts: PasswordAttempts = PasswordAttempts()) {
    let live = Collaboration(store: store)
    let textFileSaves = KeyedLocks()
    let assets = application.directory.publicDirectory
    let themeJSON = String(decoding: (try? JSONEncoder().encode(Themes.catalog)) ?? Data(), as: UTF8.self)
    let motionRate = (1...999_999_999).contains(rate) ? rate : 33
    let secure = secureCookies ?? (application.http.server.configuration.tlsConfiguration != nil)
    // Without HTTPS the browser drops the SameSite=None asset cookie, so the lease URL alone grants access.
    let webSessions = WebPresentationSessions(requireCookie: secure)
    // Tartós munkamenetek (FileSessions): újraindítás után sem lép ki senki, a token sem változik (nincs lapújratöltés).
    let sessionStore = FileSessions(directory: store.dataRoot)
    application.sessions.use { _ in sessionStore }
    application.sessions.configuration = .init(cookieName: "thinknodes_session") { sessionID in
        .init(string: sessionID.string, path: "/", isSecure: secure, isHTTPOnly: true, sameSite: .lax)
    }
    #if !DEBUG
    var middlewares = Middlewares()
    for middleware in application.middleware.resolve() where !(middleware is RouteLoggingMiddleware) {
        middlewares.use(middleware)
    }
    application.middleware = middlewares
    #endif
    application.middleware.use(InvalidAddressMiddleware())
    application.middleware.use(ThinkNodesPublicFiles(directory: assets))
    let app = application.grouped(application.sessions.middleware)
    application.routes.defaultMaxBodySize = "16mb"

    app.get("health") { _ in "ok" }
    // Napló (ThinkTrack, docs/THINKTRACK.md): oldal, API és élő értesítés (TrackRoutes.swift).
    let track = TrackLive(store: store)
    // Leálláskor a hosszú lekérdezések és az élő kapcsolatok elengednek, mielőtt a HTTP-szerver leáll (a Vapor az
    // életciklus-kezelőket a szerver leállítása előtt hívja).
    application.lifecycle.use(LiveShutdown(live: live, track: track))
    track.register(app)
    live.onAccessChange = { [weak track] in track?.dropConnections() }
    application.lifecycle.use(TrackShutdown(track: track))

    /// Hosszú lekérdezés várt „lejárt” esete (410): a kliens közben elhagyta a lapot, vagy a csatornája lejárt (pl. szerver-
    /// újraindítás után). Nem hiba, ezért nem dobjuk: a Vapor hibakezelője minden dobott hibát figyelmeztetésként naplózott
    /// (lapbezárásonként egy sor). A kliens ugyanúgy kezeli (jelenlét: újracsatlakozik, lapváltozás: újratölti az oldalt).
    @Sendable func goneResponse() -> Response { Response(status: .gone, headers: ["Cache-Control": "no-store"]) }
    @Sendable func quietGone(_ body: () async throws -> Response) async throws -> Response {
        do { return try await body() } catch let error as any AbortError where error.status == .gone { return goneResponse() }
    }
    application.get("api", "page-changes", ":id") { req async throws -> Response in
        guard let id = req.parameters.get("id").flatMap(UUID.init(uuidString:)),
              let since = req.query[String.self, at: "since"].flatMap(UUID.init(uuidString:)) else { throw Abort(.badRequest) }
        return try await quietGone {
            let version = try await live.pages.wait(id, since: since, on: req.eventLoop)
            return response(version.uuidString, type: "text/plain; charset=utf-8")
        }
    }

    // Nincs-e még egyetlen fiók sem az adatmappában (tesztmódban nem számít: ott mindenki admin).
    @Sendable func withoutAccounts(_ req: Request) async throws -> Bool {
        guard !store.testMode else { return false }
        return try await req.application.threadPool.runIfActive { try store.allUsers().isEmpty }
    }

    app.get("login") { req async throws -> Response in
        let next = safeNext(req.query[String.self, at: "next"])
        let updates = next == "/" || next == "/admin" ? nil : live.pages.subscribe(.index)
        return loginPage(req, next: next, noAccounts: try await withoutAccounts(req), google: google != nil, updates: updates)
    }

    // Google-bejelentkezés (GoogleSignIn.swift): indítás, majd visszatérés a Google-től.
    let googleKeys = ["google-state", "google-nonce", "google-verifier", "google-next"]
    app.get("login", "google") { req async throws -> Response in
        guard let google else { throw Abort(.notFound) }
        let state = GoogleSignIn.secret(), nonce = GoogleSignIn.secret(), verifier = GoogleSignIn.secret()
        for (key, value) in zip(googleKeys, [state, nonce, verifier, safeNext(req.query[String.self, at: "next"])]) {
            req.session.data[key] = value
        }
        return redirect(google.authorizationURL(redirect: google.redirect(for: req, secure: secure),
                                                state: state, nonce: nonce, verifier: verifier))
    }

    app.get("login", "google", "callback") { req async throws -> Response in
        guard let google else { throw Abort(.notFound) }
        let pending = req.hasSession ? googleKeys.map { req.session.data[$0] } : [nil, nil, nil, nil]
        if req.hasSession { googleKeys.forEach { req.session.data[$0] = nil } }
        let next = safeNext(pending[3])
        func failed(_ message: String) async throws -> Response {
            let response = loginPage(req, next: next, message: message, noAccounts: try await withoutAccounts(req), google: true)
            response.status = .unauthorized
            return response
        }
        guard let state = pending[0], let nonce = pending[1], let verifier = pending[2],
              req.query[String.self, at: "state"] == state else {
            return try await failed("A Google-bejelentkezés lejárt vagy megszakadt. Próbáld újra.")
        }
        guard let code = req.query[String.self, at: "code"], !code.isEmpty else {
            return try await failed("A Google-bejelentkezés megszakadt.")
        }
        let email: String
        do {
            let form = google.tokenRequest(code: code, redirect: google.redirect(for: req, secure: secure), verifier: verifier)
            email = try google.verifiedEmail(idToken: try await google.exchange(req, form), nonce: nonce)
        } catch {
            req.logger.warning("Google sign-in failed: \((error as? any AbortError)?.reason ?? String(describing: error))")
            return try await failed("A Google-bejelentkezés nem sikerült. Próbáld újra.")
        }
        guard let user = try await req.application.threadPool.runIfActive({ try store.user(google: email) }) else {
            // Ismeretlen fiók: ha a hozzáférés-kérés be van kapcsolva, a kérelem oldalára jut (a cím a munkamenetben marad).
            if try await req.application.threadPool.runIfActive({ try store.accessRequestState(email: email) }) != .closed {
                req.session.data["google-request"] = email
                return redirect("/login/request")
            }
            return try await failed("A(z) \(email) Google-fiókhoz nem tartozik ThinkNodes-fiók. Kérd meg az adminisztrátort, hogy rendelje hozzá a fiókodhoz.")
        }
        try await signIn(req, user: user, google: email)
        return redirect(next)
    }

    // Hozzáférés-kérés: csak a Google-től visszatért, igazolt címmel (a munkamenet „google-request” értéke).
    app.get("login", "request") { req async throws -> Response in
        guard google != nil, req.hasSession, let email = req.session.data["google-request"] else { return redirect("/login") }
        let (known, state) = try await req.application.threadPool.runIfActive {
            (try store.user(google: email) != nil, try store.accessRequestState(email: email))
        }
        // Közben jóváhagyták: a Google-belépés már sikerülni fog.
        if known { return redirect("/login/google") }
        return accessRequestPage(req, email: email, state: state)
    }

    app.post("login", "request") { req async throws -> Response in
        struct Form: Content { var name: String; var csrf: String }
        guard google != nil, req.hasSession, let email = req.session.data["google-request"] else { return redirect("/login") }
        let form = try req.content.decode(Form.self)
        try verify(req, token: form.csrf)
        do {
            try await req.application.threadPool.runIfActive { try store.requestAccess(email: email, name: form.name) }
        } catch let error as any AbortError {
            let state = try await req.application.threadPool.runIfActive { try store.accessRequestState(email: email) }
            let response = accessRequestPage(req, email: email, state: state, message: error.reason, name: form.name)
            response.status = error.status
            return response
        }
        live.accountChanged()
        return redirect("/login/request")
    }

    app.post("login") { req async throws -> Response in
        let form = try req.content.decode(LoginForm.self)
        try verify(req, token: form.csrf)
        let next = safeNext(form.next)
        // Jelszópróbák korlátja (CODEX B8): elfogyott keretnél a jelszó meg sem vizsgálódik.
        let attemptKey = "login:" + form.name.lowercased()
        guard passwordAttempts.allowed(req, target: attemptKey) else {
            let response = loginPage(req, next: next, message: PasswordAttempts.message,
                                     noAccounts: try await withoutAccounts(req), google: google != nil)
            response.status = .tooManyRequests
            return response
        }
        let user = try await req.application.threadPool.runIfActive { () throws -> User? in
            guard validUserName(form.name), (1...72).contains(form.password.utf8.count),
                  let user = try store.user(named: form.name, ignoringCase: true),
                  try Bcrypt.verify(form.password, created: user.passwordHash) else { return nil }
            return user
        }
        guard let user else {
            passwordAttempts.failed(req, target: attemptKey)
            let response = loginPage(req, next: next, message: "Hibás felhasználónév vagy jelszó.",
                                     noAccounts: try await withoutAccounts(req), google: google != nil)
            response.status = .unauthorized
            return response
        }
        try await signIn(req, user: user)
        return redirect(next)
    }

    app.post("logout") { req -> Response in
        struct Form: Content { var csrf: String }
        try verify(req, token: req.content.decode(Form.self).csrf)
        track.endSession(req.session.id?.string)
        live.endSession(req.session.id?.string)
        req.session.destroy()
        return redirect("/")
    }

    app.get { req async throws -> Response in
        let identity = try session(req, store: store)
        if try await req.application.threadPool.runIfActive({ try store.settings().requireLogin }) && identity.user == nil { return redirect("/login") }
        let updates = live.pages.subscribe(.index)
        let projects = try await req.application.threadPool.runIfActive {
            try store.list(user: identity.user, rootsOnly: true, unlocks: identity.unlocks).map { item -> ProjectCard in
                let access = try store.access(item.path, sheet: item.worksheet, user: identity.user, unlocks: identity.unlocks)
                return ProjectCard(path: item.path, worksheet: item.worksheet, access: access,
                                   count: access.readable ? try store.list(user: identity.user, childrenOf: item.path, recursive: true, unlocks: identity.unlocks).count : 0,
                                   title: store.folderTitles([item.path.parts[0]]).first.flatMap { $0 == item.path.parts[0] ? nil : $0 } ?? item.worksheet.title)
            }
        }
        // Lap nélküli projekt (csak fájlok, almappák): mappakártya, a mappalistát nyitja.
        let folders = try await req.application.threadPool.runIfActive {
            store.sheetlessProjects(user: identity.user, unlocks: identity.unlocks).map { item in
                (path: item.path, access: item.access,
                 count: item.access.readable ? (try? store.list(user: identity.user, childrenOf: item.path, recursive: true, unlocks: identity.unlocks).count) ?? 0 : 0)
            }
        }
        // `?previews=svg`: a régi háttérkép (SVG-előnézet + CSS-elmosás) – a betöltési idő összehasonlításához (Tests/Perf/main-page.py).
        let raster = PreviewRaster.available && req.query[String.self, at: "previews"] != "svg"
        // Közösségi előnézet: a főoldalon fix kép (Public/social.png), tartalom nélkül.
        let social = WebAsset.origin(of: req).map {
            SocialMeta(title: "ThinkNodes", description: "Közös ötletvászon: munkalapok, dobozok és vonalak, közös szerkesztéssel.",
                       url: $0 + "/", image: $0 + "/social.png")
        }
        return indexPage(projects, folders: folders, session: identity, dataFolder: store.dataDirectoryPath, updates: updates, raster: raster, social: social)
    }

    app.get("open") { req -> Response in
        guard let input = req.query[String.self, at: "path"],
              let path = try? worksheetPath(input.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            return missingPage(try session(req, store: store))
        }
        return redirect("/" + path.url)
    }

    configureAdmin(app, store: store, live: live, google: google != nil)
    configureAccount(app, store: store, live: live, passwordAttempts: passwordAttempts)

    app.get("edit", "**") { req async throws -> Response in
        let identity = try session(req, store: store)
        let rawEdit = req.parameters.getCatchall().map { $0.removingPercentEncoding ?? $0 }
        let existing: WorksheetPath? = try? await store.sheetPath(req)
        let found = existing == nil ? false : try await req.application.threadPool.runIfActive { store.pageExists(existing!) }
        guard let path = existing, found else {
            // Az ASCII-névátállítás előtti cím: átirányítás az újra.
            if let moved = try await req.application.threadPool.runIfActive({ store.migratedAddress(rawEdit) }) {
                return redirect("/edit/" + moved.map(WorksheetPath.encodeSegment).joined(separator: "/") + (req.url.query.map { "?" + $0 } ?? ""))
            }
            return missingPage(identity, updates: live.pages.subscribe(.index))
        }
        // A szerkesztő mindig a lap kifejezett címén fut (`/edit/mappa/lapnév`): a mentés ide megy, nem a mappa címére.
        if req.parameters.getCatchall().map(\.precomposedStringWithCanonicalMapping) != path.parts + [path.sheet ?? ""] {
            return redirect("/edit/" + path.url + (req.url.query.map { "?" + $0 } ?? ""))
        }
        let updates = live.pages.subscribe(.editor(path.url))
        let user = identity.user
        let worksheet: Worksheet
        do {
            worksheet = try await req.application.threadPool.runIfActive { try store.load(path, user: user, unlocks: identity.unlocks) }
        } catch let error as any AbortError where error.status == .notFound {
            return missingPage(identity, updates: live.pages.subscribe(.index))
        } catch let error as any AbortError where error.status == .unauthorized {
            return redirect("/login?next=/edit/" + path.url)
        } catch let error as any AbortError where error.status == .forbidden {
            return accessDeniedPage(identity, updates: live.pages.subscribe(.index))
        } catch let error as any AbortError where error.status == .locked {
            return unlockPage(req, path: path, identity: identity, editing: true, updates: live.pages.subscribe(.index))
        }
        let labels = try await req.application.threadPool.runIfActive { store.folderTitles(path.parts) + (path.isMain ? [] : [worksheet.title]) }
        let (access, local, storedPrefs, siblings) = try await req.application.threadPool.runIfActive {
            (try store.access(path, sheet: worksheet, user: user, unlocks: identity.unlocks),
             [assets + "vendor/vue.js", assets + "lib/d3-zoom.js"].allSatisfy { FileManager.default.fileExists(atPath: $0) },
             try user.flatMap { try store.settings().preferences?[$0.name] },
             // A mappa látható lapjai ábécérendben (a fejléc lapléptető nyilaihoz).
             ((try? store.folderListing(path.folderMain, user: user, unlocks: identity.unlocks))?.sheets ?? [])
                .sorted { ($0.path.sheet ?? "").localizedStandardCompare($1.path.sheet ?? "") == .orderedAscending })
        }
        // Lapléptető a fejléc közepén: a mappa előző / következő lapja ábécérendben, körbe. Két lapnál csak a jobbra nyíl
        // (a másik lapra), egy lapnál nincs. A súgóban a lap címe.
        let sheetNav: String = {
            guard siblings.count > 1, let index = siblings.firstIndex(where: { $0.path.url == path.url }) else { return "" }
            func arrow(_ offset: Int, _ symbol: String, _ label: String) -> String {
                let item = siblings[(index + offset + siblings.count) % siblings.count]
                return "<a class=\"\(headerButtonClass) sheet-step\" data-sheet-nav href=\"/edit/\(item.path.url)\" title=\"\(label): \(escaped(item.worksheet.title))\" aria-label=\"\(label): \(escaped(item.worksheet.title))\">\(uiIcon(symbol))</a>"
            }
            return "<nav class=\"sheet-nav\" aria-label=\"Lapok a mappában\">" + (siblings.count > 2 ? arrow(-1, "left", "Előző lap") : "") + arrow(1, "right", "Következő lap") + "</nav>"
        }()
        // A lap oldaltérképes nézete: ide kerül, aki a lapot olvashatja, de nem szerkesztheti (a csak olvasható szerkesztőig:
        // docs/sitemap-plan.md 6/2), és ide mutat a szkript nélküli látogató linkje.
        let viewAddress = "/" + path.folderURL + "?sheet=" + encodeQuery(path.sheet ?? path.name)
        guard access.editable else { return redirect(viewAddress) }
        let csrf = token(req)
        // Nagy szövegfájl külön ablakos szerkesztője (docs/node-types.md, text típus 5. pont): `?text=<doboz>`.
        if let nodeID = req.query[String.self, at: "text"] {
            guard validSlug(nodeID), let node = worksheet.nodes.first(where: { $0.id == nodeID }), let file = node.file,
                  node.isTextFile, node.type != "table", !file.isCommon else {
                return missingPage(identity, updates: live.pages.subscribe(.index))
            }
            let name = file.displayName(image: false)
            return htmlPage(title: name, body: """
                <div class="editor-root">
                \(siteHeader(path: path.isMain ? path.folderURL : path.url, project: worksheet.title, user: user, csrf: csrf, editing: true, here: viewAddress))
                <main id="text-editor" class="text-editor" data-path="\(path.url)" data-node="\(escaped(nodeID))" data-csrf="\(csrf)" data-rev="\(file.rev ?? 0)" data-name="\(escaped(name))" data-limit="\(largeTextLimit)">
                  <div class="text-editor-bar"><strong>\(escaped(name))</strong><span class="text-editor-status" role="status">Betöltés…</span>
                    <button type="button" class="button primary" data-save disabled>\(uiIcon("save"))Mentés</button>
                    <a class="button" href="/edit/\(path.url)">\(uiIcon("file"))Vissza a lapra</a></div>
                  <textarea class="text-editor-area" aria-label="Fájl tartalma" spellcheck="false" disabled></textarea>
                  <noscript><p>A szerkesztőhöz JavaScript szükséges.</p></noscript>
                </main></div>
                <script type="module" src="/text-editor.js?v=1"></script>
                """, footer: false)
        }
        let loading = local ? "Szerkesztő betöltése…" : "A szerkesztőhöz futtasd a teljes ./build.sh parancsot."
        let prefs = storedPrefs ?? UserPreferences()
        let preferences = String(decoding: try JSONEncoder().encode(prefs), as: UTF8.self)
        return htmlPage(title: worksheet.title, body: """
            <div class="editor-root">
            \(siteHeader(path: path.isMain ? path.folderURL : path.url, project: worksheet.title, user: user, csrf: csrf, centerAction: sheetNav, editing: true, labels: labels, here: viewAddress))
            <main id="editor" data-themes="\(escaped(themeJSON))" data-preferences="\(escaped(preferences))" data-path="\(path.url)" data-folder="\(path.folderURL)" data-csrf="\(csrf)" data-motion-rate="\(motionRate)" data-role="\(user?.role.rawValue ?? "guest")" data-user="\(escaped(user?.name ?? ""))" data-manage="\(access.manageable && user?.role != .guest)" data-protected="\(access.protectedByPassword)">
              <p class="editor-loading">\(loading)</p>
              <noscript><p>A szerkesztőhöz JavaScript szükséges.</p><a href="\(escaped(viewAddress))">Megtekintés</a></noscript>
            </main></div>
            """, scripts: local, updates: updates, footer: false)
    }

    app.get("api", "worksheet", "**") { req async throws -> Response in
        let identity = try session(req, store: store)
        let path = try await store.sheetPath(req)
        let worksheet = try await req.application.threadPool.runIfActive {
            try store.load(path, user: identity.user, unlocks: identity.unlocks)
        }
        let response = try worksheetResponse(worksheet)
        // A lap mappája (egy mappában több lap lehet): a szerkesztő ebből számolja egy áthúzott fájldoboz forrását.
        response.headers.replaceOrAdd(name: "X-ThinkNodes-Folder", value: path.folderURL)
        return response
    }

    application.webSocket("api", "motion", "**", maxFrameSize: 512) { req, socket in
        guard let path = try? store.sheetPath(req.parameters.getCatchall()) else { socket.close(promise: nil); return }
        socket.onText { socket, client in live.attach(socket, path: path, client: client) }
    }

    application.post("api", "presence", "**") { req async throws -> Response in
        struct Form: Content {
            let action: String
            let node: String?
            let edge: String?
            let point: Point?
            let since: String?
            let editing: Bool?
            let revision: Int?
            let checkpointRevision: Int?
            let away: Bool?
            let mode: String?
        }
        let path = try await store.sheetPath(req)
        let sessions = req.application.sessions
        guard let cookie = req.cookies[sessions.configuration.cookieName],
              let token = req.headers.first(name: "X-CSRF-Token") else { throw Abort(.forbidden) }
        let form = try req.content.decode(Form.self)
        guard ["poll", "select", "view-select", "leave", "checkpoint", "resign", "ping", "status", "present", "unpresent"].contains(form.action),
              let client = req.headers.first(name: "X-Worksheet-Client"),
              client.count == 32, validSlug(client) else { throw Abort(.badRequest) }
        @Sendable func state(_ action: String, since: String?) async throws -> (LiveState, EventLoopFuture<Void>?) {
            // A long poll can outlive logout. Read the current session on wake and
            // keep polling responses from refreshing or rewriting session cookies.
            guard let data = try await sessions.driver.readSession(.init(string: cookie.string), for: req).get(),
                  data["csrf"] == token else { throw Abort(.forbidden) }
            return try await req.application.threadPool.runIfActive {
                let user = try authenticatedUser(data, store: store)
                if data["user"] != nil && user == nil { throw Abort(.unauthorized) }
                return try live.presence(path, user: user, client: client, action: action,
                                  node: form.node, edge: form.edge, since: since, loop: req.eventLoop, editing: form.editing == true,
                                  revision: form.revision, checkpointRevision: form.checkpointRevision, unlocks: documentUnlocks(data), point: form.point,
                                  away: action == "snapshot" ? nil : form.away, mode: form.mode, session: cookie.string)
            }
        }
        var (snapshot, wait) = try await state(form.action, since: form.since)
        if let wait {
            try await wait.get()
            // A várakozás alatt a kliens elhagyta a lapot (leave, újratöltés) vagy a szobája lejárt: csendes 410 (goneResponse).
            do { snapshot = try await state("snapshot", since: nil).0 }
            catch let error as any AbortError where error.status == .gone { return goneResponse() }
        }
        let result = Response()
        try result.content.encode(snapshot)
        result.headers.replaceOrAdd(name: .cacheControl, value: "no-store")
        return result
    }

    // Csevegés munkalaponként (csak bejelentkezve): GET az előzmények, POST {text} új üzenet, POST {delete} törlés.
    // A dátumok ISO 8601 alakban mennek; az új / törölt üzenet a WebSocketen is megy a szobának.
    app.get("api", "chat", "**") { req async throws -> Response in
        let identity = try session(req, store: store)
        let path = try await store.sheetPath(req)
        let messages = try await req.application.threadPool.runIfActive {
            try store.chat(path, user: identity.user, unlocks: identity.unlocks)
        }
        return try chatResponse(messages)
    }
    app.post("api", "chat", "**") { req async throws -> Response in
        struct Form: Content { var text: String?; var delete: String? }
        let identity = try session(req, store: store)
        try verify(req, token: req.headers.first(name: "X-CSRF-Token"))
        let path = try await store.sheetPath(req)
        let form = try req.content.decode(Form.self)
        struct Deleted: Encodable { let id: String; let deleted = true }
        struct Frame<T: Encodable>: Encodable { let chat: T }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if let id = form.delete {
            try await req.application.threadPool.runIfActive { try store.deleteChat(path, id: id, user: identity.user, unlocks: identity.unlocks) }
            live.broadcastChat(path, message: String(decoding: try encoder.encode(Frame(chat: Deleted(id: id))), as: UTF8.self))
            return try chatResponse(Deleted(id: id))
        }
        let message = try await req.application.threadPool.runIfActive {
            try store.postChat(path, text: form.text ?? "", user: identity.user, unlocks: identity.unlocks)
        }
        live.broadcastChat(path, message: String(decoding: try encoder.encode(Frame(chat: message)), as: UTF8.self))
        return try chatResponse(message)
    }

    app.post("api", "subworksheet", "**") { req async throws -> Response in
        let identity = try session(req, store: store)
        let user = identity.user
        try verify(req, token: req.headers.first(name: "X-CSRF-Token"))
        let path = try await store.sheetPath(req)
        let sheet = try await req.application.threadPool.runIfActive {
            try store.open(path, user: user, createOnly: true, unlocks: identity.unlocks)
        }
        live.pages.publish(.structure, at: path)
        return try worksheetResponse(sheet)
    }

    // Új munkalap egy meglévő mappában (`Lapnev.thnode`, docs/files-plan.md); a `**` a mappa címe.
    // Új projekt, mappa vagy munkalap névvel (`{"kind": "project" | "folder" | "sheet", "name": "Bármilyen név"}`): a név a
    // lap címe, a mappa- és fájlnév a tisztított, kisbetűs, szóköz nélküli alakja, foglaltnál sorszámmal (createNamed).
    @Sendable func createNamed(_ req: Request) async throws -> [String: String] {
        struct Form: Content { let kind: String; let name: String }
        let identity = try session(req, store: store)
        try verify(req, token: req.headers.first(name: "X-CSRF-Token"))
        let form = try req.content.decode(Form.self)
        guard let kind = WorksheetStore.NewItem(rawValue: form.kind) else { throw Abort(.badRequest) }
        let parent = req.parameters.getCatchall().map { $0.removingPercentEncoding ?? $0 }
        let path = try await req.application.threadPool.runIfActive {
            try store.createNamed(kind, in: parent, name: form.name, user: identity.user, unlocks: identity.unlocks)
        }
        live.pages.publish(.structure, at: path)
        return ["path": path.url]
    }
    app.post("api", "create", use: createNamed)
    app.post("api", "create", "**", use: createNamed)
    // Név ellenőrzése a jóváhagyás előtt (Public/name-dialog.js): `?kind=project|folder|sheet&name=…[&current=<mostani fizikai név>]`
    // → {name: fizikai név, available, reason}. Átnevezésnél a foglalt név hiba; létrehozásnál a sorszámos alak.
    @Sendable func checkName(_ req: Request) async throws -> Response {
        struct Result: Encodable { let name: String; let available: Bool; let reason: String? }
        let identity = try session(req, store: store)
        guard let kind = req.query[String.self, at: "kind"].flatMap(WorksheetStore.NewItem.init(rawValue:)),
              let name = req.query[String.self, at: "name"] else { throw Abort(.badRequest) }
        let current = req.query[String.self, at: "current"].flatMap { $0.isEmpty ? nil : $0 }
        let parent = req.parameters.getCatchall().map { $0.removingPercentEncoding ?? $0 }
        let result = try await req.application.threadPool.runIfActive {
            try store.checkName(kind, in: parent, name: String(name.prefix(500)), current: current, user: identity.user, unlocks: identity.unlocks)
        }
        let body = try JSONEncoder().encode(Result(name: result.name, available: result.available, reason: result.reason))
        let response = Response(headers: ["Content-Type": "application/json; charset=utf-8", "Cache-Control": "no-store"])
        response.body = .init(data: body)
        return response
    }
    app.get("api", "name-check", use: checkName)
    app.get("api", "name-check", "**", use: checkName)
    app.post("api", "sheet", "**") { req async throws -> [String: String] in
        struct Form: Content { let name: String }
        let identity = try session(req, store: store)
        try verify(req, token: req.headers.first(name: "X-CSRF-Token"))
        let name = try req.content.decode(Form.self).name.trimmingCharacters(in: .whitespaces)
        let folder = req.parameters.getCatchall()
        let path = try await req.application.threadPool.runIfActive { () throws -> WorksheetPath in
            _ = try store.open(WorksheetPath(folder: folder, sheet: name, main: false), user: identity.user, createOnly: true, unlocks: identity.unlocks)
            return try store.sheetPath(folder + [name])
        }
        live.pages.publish(.structure, at: path)
        return ["path": path.url]
    }

    /// Mappa vagy projekt átnevezése után a rá mutató laplinkek az új helyre (közös szerkesztésen át, hogy a nyitott
    /// szerkesztők is megkapják). Visszaadja azoknak a lapoknak a címét, amelyeket nem sikerült menteni.
    @Sendable func updateFolderLinks(project: String, from old: [String], to new: [String], identity: SessionInfo) -> [String] {
        store.folderLinkUpdates(project: project, from: old, to: new).compactMap { item in
            (try? live.update(item.path, sheet: item.sheet, user: identity.user, client: nil, unlocks: identity.unlocks)) == nil ? item.path.url : nil
        }
    }

    // Mappalista kezelése (docs/files-plan.md 4. szakasz): fájl átnevezése, lomtárba tétele, publikus joga; almappa
    // átnevezése és lomtárba tétele. A `**` a mappa címe.
    app.post("api", "folder", "**") { req async throws -> [String: String] in
        struct Form: Content { let action: String; let name: String; let value: String? }
        let identity = try session(req, store: store)
        try verify(req, token: req.headers.first(name: "X-CSRF-Token"))
        let form = try req.content.decode(Form.self)
        let folder = try WorksheetPath(req.parameters.getCatchall())
        let (user, unlocks) = (identity.user, identity.unlocks)
        let result = try await req.application.threadPool.runIfActive { () throws -> String? in
            switch form.action {
            case "rename-file":
                try store.renameFolderFile(folder, from: form.name, to: form.value ?? "", user: user, unlocks: unlocks)
            case "trash-file":
                try store.trashFolderFile(folder, named: form.name, user: user, unlocks: unlocks)
            case "public-file":
                try store.setFolderFilePublic(folder, named: form.name, publicAccess: form.value == "true", user: user, unlocks: unlocks)
            case "rename-folder":
                let renamed = try store.renameSubfolder(folder, named: form.name, to: form.value ?? "", user: user, unlocks: unlocks)
                let failed = updateFolderLinks(project: folder.parts[0], from: folder.parts + [form.name.precomposedStringWithCanonicalMapping],
                                               to: renamed.parts, identity: identity)
                if !failed.isEmpty { req.logger.warning("Folder rename: links not updated in \(failed)") }
                return renamed.url
            case "trash-folder":
                try store.trashSubfolder(folder, named: form.name, user: user, unlocks: unlocks)
            default: throw Abort(.badRequest)
            }
            return nil
        }
        live.pages.publish(form.action.hasSuffix("folder") ? .structure : .attachments, at: folder)
        return result.map { ["path": $0] } ?? [:]
    }

    // Nagy fájl (12 MiB fölött) feltöltése a mappalistába: a törzs streamelve kerül a lemezre (legfeljebb 4 GiB).
    app.on(.POST, "api", "folder-upload", "**", body: .stream) { req async throws -> Response in
        let identity = try session(req, store: store)
        try verify(req, token: req.headers.first(name: "X-CSRF-Token"))
        let folder = try WorksheetPath(req.parameters.getCatchall())
        guard let name = req.query[String.self, at: "name"]?.precomposedStringWithCanonicalMapping else { throw Abort(.badRequest) }
        let temporary = try await req.application.threadPool.runIfActive {
            try store.beginFolderUpload(folder, named: name, user: identity.user, unlocks: identity.unlocks)
        }
        do {
            let handle = try FileHandle(forWritingTo: temporary)
            defer { try? handle.close() }
            var size: Int64 = 0
            for try await chunk in req.body {
                size += Int64(chunk.readableBytes)
                guard size <= folderUploadLimit else { throw Abort(.payloadTooLarge, reason: "A fájl legfeljebb 4 GiB lehet.") }
                let data = Data(buffer: chunk)
                try await req.application.threadPool.runIfActive { try handle.write(contentsOf: data) }
            }
            try await req.application.threadPool.runIfActive {
                try store.finishFolderUpload(folder, temporary: temporary, named: name, user: identity.user, unlocks: identity.unlocks)
            }
        } catch {
            // Csak a saját, félbemaradt ideiglenes fájl törlődik.
            try? FileManager.default.removeItem(at: temporary)
            throw error
        }
        live.pages.publish(.attachments, at: folder)
        return Response(status: .created)
    }

    // „Fájlok a vászonra”: a lap mappájának azon fájljai, amelyek a lapon nincsenek dobozon, új dobozként a lapra.
    app.post("api", "place-files", "**") { req async throws -> [String: Int] in
        let identity = try session(req, store: store)
        try verify(req, token: req.headers.first(name: "X-CSRF-Token"))
        let path = try await store.sheetPath(req)
        let added = try await req.application.threadPool.runIfActive { () throws -> Int in
            let current = try store.load(path, user: identity.user, unlocks: identity.unlocks)
            let placed = try store.placingFolderFiles(path, user: identity.user, unlocks: identity.unlocks)
            guard placed.nodes.count != current.nodes.count else { return 0 }
            _ = try live.update(path, sheet: placed, user: identity.user, client: nil, unlocks: identity.unlocks)
            return placed.nodes.count - current.nodes.count
        }
        return ["added": added]
    }

    app.put("api", "worksheet", "**") { req async throws -> Response in
        let identity = try session(req, store: store)
        let user = identity.user
        guard user != nil || req.hasSession else { throw Abort(.unauthorized) }
        try verify(req, token: req.headers.first(name: "X-CSRF-Token"))
        let submitted = try req.content.decode(Worksheet.self)
        guard let match = req.headers.first(name: .ifMatch) else {
            throw Abort(.preconditionRequired, reason: "A mentéshez szükséges a munkalap revíziója.")
        }
        guard match == etag(submitted.revision) else {
            throw Abort(.badRequest, reason: "Érvénytelen mentési revízió.")
        }
        let path = try await store.exactSheetPath(req)
        let client = req.headers.first(name: "X-Worksheet-Client")
        let worksheet = try await req.application.threadPool.runIfActive { try live.update(path, sheet: submitted, user: user, client: client, unlocks: identity.unlocks) }
        return try worksheetResponse(worksheet)
    }

    // Mentett állapotok: lista, új mentés, visszaállítás (admin és szerkesztő).
    app.get("api", "versions", "**") { req async throws -> WorksheetStore.VersionList in
        let identity = try session(req, store: store)
        let path = try await store.sheetPath(req)
        return try await req.application.threadPool.runIfActive {
            try store.versions(path, user: identity.user, unlocks: identity.unlocks)
        }
    }

    app.post("api", "versions", "**") { req async throws -> Response in
        struct VersionAction: Content { let action: String; let number: Int?; let revision: Int? }
        let identity = try session(req, store: store)
        let user = identity.user
        guard user != nil || req.hasSession else { throw Abort(.unauthorized) }
        try verify(req, token: req.headers.first(name: "X-CSRF-Token"))
        let path = try await store.exactSheetPath(req)
        let body = try req.content.decode(VersionAction.self)
        switch body.action {
        case "save":
            let entry = try await req.application.threadPool.runIfActive {
                try store.saveVersion(path, user: user, unlocks: identity.unlocks)
            }
            let result = Response(status: .created)
            try result.content.encode(entry)
            return result
        case "restore":
            guard let number = body.number, let revision = body.revision else { throw Abort(.badRequest) }
            let worksheet = try await req.application.threadPool.runIfActive { () throws -> Worksheet in
                var sheet = try store.version(path, number: number, user: user, unlocks: identity.unlocks)
                sheet.revision = revision
                return try live.update(path, sheet: sheet, user: user, client: nil, unlocks: identity.unlocks, restoring: true)
            }
            return try worksheetResponse(worksheet)
        default: throw Abort(.badRequest)
        }
    }

    app.post("api", "text") { req -> Response in
        try verify(req, token: req.headers.first(name: "X-CSRF-Token"))
        let form = try req.content.decode(MarkdownForm.self)
        guard form.text.utf8.count <= 100_000 else { throw Abort(.payloadTooLarge) }
        // Markdown mindenhol a GitHub-nézettel (githubMarkdownHTML); régi, egyszerű formázó nincs.
        let html = githubMarkdownHTML(form.text, hardBreaks: form.breaks == true)
        return response(html, type: "text/html; charset=utf-8")
    }

    app.post("api", "text", "github") { req async throws -> GitHubMarkdownResponse in
        try verify(req, token: req.headers.first(name: "X-CSRF-Token"))
        let form = try req.content.decode(GitHubMarkdownRequest.self)
        guard form.sources.count <= 500, form.sources.allSatisfy({ $0.utf8.count <= 100_000 }) else { throw Abort(.payloadTooLarge) }
        return try await req.application.threadPool.runIfActive {
            GitHubMarkdownResponse(html: form.sources.map { githubMarkdownHTML($0, hardBreaks: form.breaks == true) })
        }
    }

    app.post("api", "text", "canvas") { req async throws -> CanvasMarkdownResponse in
        try verify(req, token: req.headers.first(name: "X-CSRF-Token"))
        let sources = try req.content.decode(CanvasMarkdownRequest.self).sources
        guard sources.count <= 2_000, sources.allSatisfy({ $0.utf8.count <= 100_000 }) else {
            throw Abort(.payloadTooLarge)
        }
        return try await req.application.threadPool.runIfActive {
            CanvasMarkdownResponse(blocks: sources.map { canvasMarkdown($0) })
        }
    }

    app.get("export", ":format", "**") { req async throws -> Response in
        let path = try await store.sheetPath(req)
        let identity = try session(req, store: store)
        let (worksheet, texts) = try await req.application.threadPool.runIfActive {
            let sheet = try store.load(path, user: identity.user, unlocks: identity.unlocks)
            return (sheet, try store.fileTexts(path, sheet: sheet, user: identity.user, unlocks: identity.unlocks, commonDirectory: assets))
        }
        switch req.parameters.get("format") {
        case "svg":
            let host = req.headers.first(name: .host), mode = siteMode(req)
            let rendered = try await req.application.threadPool.runIfActive {
                var svg = boardSVG(worksheet, siteHost: host, assetBase: "/" + path.url, linkBase: path.folderURL, mode: mode, fileText: { $0.file.flatMap { texts[$0.textKey] } })
                // Laplinkes előnézet-dobozok: a céllap bélyegképe (a doboz arányára vágva, 512 px, WebP) a teljes rajza helyett.
                svg = PreviewRaster.replaceLinkThumbs(svg, images: store.linkThumbnails(path, sheet: worksheet, user: identity.user, unlocks: identity.unlocks, mode: mode))
                return svg
            }
            // A letöltött SVG önálló: a szerverre mutató képek, hangok, letöltések és ikonok a fájlba ágyazva.
            let svg = await selfContainedSVG(rendered, req: req, publicDirectory: assets)
            return response("<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n" + svg,
                            type: "image/svg+xml; charset=utf-8", filename: "\(path.name).svg")
        case "thnode", "json":
            return try worksheetResponse(worksheet, filename: "\(path.name).thnode")
        case "text", "markdown":
            return response(worksheetMarkdown(worksheet), type: "text/markdown; charset=utf-8", filename: "\(path.name).md")
        default:
            throw Abort(.notFound)
        }
    }

    app.post("api", "preferences") { req async throws -> HTTPStatus in
        let user = try session(req, store: store).editor()
        try verify(req, token: req.headers.first(name: "X-CSRF-Token"))
        let prefs = try req.content.decode(UserPreferences.self)
        try await req.application.threadPool.runIfActive { try store.savePreferences(prefs, for: user.name) }
        return .noContent
    }

    app.get("api", "preview-images", "**") { req async throws -> [String] in
        let identity = try session(req, store: store)
        if identity.user == nil, try store.settings().requireLogin { throw Abort(.unauthorized) }
        let path = try await store.sheetPath(req)
        return try await req.application.threadPool.runIfActive {
            try store.contents(path, user: identity.user, unlocks: identity.unlocks)
                .filter { previewType($0) != nil }.map(\.lastPathComponent)
        }
    }

    app.get("api", "preview", "**") { req async throws -> Response in
        let identity = try session(req, store: store)
        let path = try await store.sheetPath(req)
        // `format=webp`: a főoldali kártya háttere – fix méretű, elmosott kép (PreviewRaster); ha nem készíthető, SVG jön.
        if req.query[String.self, at: "format"] == "webp",
           let file = try await req.application.threadPool.runIfActive({ try store.previewWebP(path, user: identity.user, unlocks: identity.unlocks, mode: siteMode(req)) }) {
            let result = try await req.fileio.asyncStreamFile(at: file.path)
            result.headers.replaceOrAdd(name: .contentType, value: "image/webp")
            result.headers.replaceOrAdd(name: .cacheControl, value: "no-store")
            return result
        }
        // `drawing=1`: mindig a lap rajza (a lap oldala), a szerkesztőben beállított előnézeti kép helyett is.
        let drawing = req.query[String.self, at: "drawing"] == "1"
        // A lap rajza (az oldaltérkép és a megtekintő keret képe) a revízióval, a móddal és a szerver indulásával azonosítva:
        // változatlan lapnál a böngésző 304-et kap, a több megabájtos kép nem készül el és nem megy át újra.
        let drawingTag: String?
        if drawing {
            let revision = try await req.application.threadPool.runIfActive { try store.load(path, user: identity.user, unlocks: identity.unlocks).revision }
            let tag = "\"d\(revision)-\(siteMode(req) ?? "auto")-\(serverStartTag)\""
            if req.headers.first(name: .ifNoneMatch) == tag {
                return Response(status: .notModified, headers: ["ETag": tag, "Cache-Control": "private, no-cache"])
            }
            drawingTag = tag
        } else {
            drawingTag = nil
        }
        func tagged(_ result: Response) -> Response {
            guard let drawingTag else { return result }
            result.headers.replaceOrAdd(name: .eTag, value: drawingTag)
            result.headers.replaceOrAdd(name: .cacheControl, value: "private, no-cache")
            return result
        }
        switch try await req.application.threadPool.runIfActive({ try store.preview(path, user: identity.user, unlocks: identity.unlocks, mode: siteMode(req), drawing: drawing) }) {
        case .drawing(let svg):
            // `fill=1`: az előnézetes doboz teljesen kitöltése (levágva), a rajz saját arányától függetlenül.
            guard req.query[String.self, at: "fill"] == "1", let range = svg.range(of: "<svg "),
                  !svg[range.lowerBound...].prefix(while: { $0 != ">" }).contains("preserveAspectRatio") else {
                return tagged(response(svg, type: "image/svg+xml; charset=utf-8"))
            }
            return tagged(response(svg.replacingCharacters(in: range, with: "<svg preserveAspectRatio=\"xMidYMid slice\" "), type: "image/svg+xml; charset=utf-8"))
        case .image(let file, let mime):
            if req.query[String.self, at: "fill"] == "1", mime.hasPrefix("image/svg"),
               let text = try? await req.application.threadPool.runIfActive({ try String(contentsOf: file, encoding: .utf8) }),
               let range = text.range(of: "<svg "), !(text[range.lowerBound...].prefix(while: { $0 != ">" }).contains("preserveAspectRatio")) {
                let result = response(text.replacingCharacters(in: range, with: "<svg preserveAspectRatio=\"xMidYMid slice\" "), type: mime)
                result.headers.replaceOrAdd(name: "Content-Security-Policy", value: "sandbox; default-src 'none'; style-src 'unsafe-inline'; img-src data:")
                return result
            }
            let result = try await req.fileio.asyncStreamFile(at: file.path)
            result.headers.replaceOrAdd(name: .contentType, value: mime)
            result.headers.replaceOrAdd(name: "Content-Security-Policy", value: "sandbox; default-src 'none'; style-src 'unsafe-inline'; img-src data:")
            result.headers.replaceOrAdd(name: .cacheControl, value: "no-store")
            return result
        }

    }

    // Közösségi előnézet képe (Open Graph `og:image`): a lap rajza 1200 × 630-as PNG-ként, csak belépés nélkül is olvasható
    // (publikus) lapról – a jogot névtelen látogatóként nézi (WorksheetStore.socialImage), a kérő fiókjától függetlenül.
    app.get("api", "social", "**") { req async throws -> Response in
        guard let path = try? await store.sheetPath(req) else { throw Abort(.notFound) }
        guard let file = try? await req.application.threadPool.runIfActive({ try store.socialImage(path) }) else { throw Abort(.notFound) }
        let result = try await req.fileio.asyncStreamFile(at: file.path)
        result.headers.replaceOrAdd(name: .contentType, value: "image/png")
        result.headers.replaceOrAdd(name: .cacheControl, value: "public, max-age=3600")
        result.headers.replaceOrAdd(name: "X-Content-Type-Options", value: "nosniff")
        return result
    }

    // Egy doboz önálló rajza (a tartalmas dobozok nyugalmi képe a szerkesztőben; docs/render-plan.md 5. pont): `?id=<doboz>`.
    // Az ETag a rajz tartalmi kulcsa: változatlan doboznál 304; a szerkesztő a címbe is beleteszi a saját kulcsát (`v`).
    app.get("api", "box-svg", "**") { req async throws -> Response in
        let identity = try session(req, store: store)
        let path = try await store.sheetPath(req)
        guard let id = req.query[String.self, at: "id"], validSlug(id) else { throw Abort(.badRequest) }
        let mode = siteMode(req)
        let (svg, tag) = try await req.application.threadPool.runIfActive {
            try store.boxDrawing(path, node: id, user: identity.user, unlocks: identity.unlocks, mode: mode)
        }
        let etag = "\"" + tag + "\""
        let result = req.headers.first(name: .ifNoneMatch) == etag ? Response(status: .notModified) : response(svg, type: "image/svg+xml; charset=utf-8")
        result.headers.replaceOrAdd(name: .eTag, value: etag)
        result.headers.replaceOrAdd(name: .cacheControl, value: "private, no-cache")
        return result
    }

    app.get("api", "web-presentations", "**") { req async throws -> [WebPresentationInfo] in
        let identity = try session(req, store: store)
        let path = try await store.sheetPath(req)
        return try await req.application.threadPool.runIfActive {
            try store.webPresentations(in: path, user: identity.user, unlocks: identity.unlocks)
        }
    }

    app.patch("api", "web-presentations", "**") { req async throws -> HTTPStatus in
        let identity = try session(req, store: store)
        let user = try identity.editor()
        try verify(req, token: req.headers.first(name: "X-CSRF-Token"))
        let path = try await store.sheetPath(req)
        let settings = try req.content.decode(WebPresentationSettings.self)
        try await req.application.threadPool.runIfActive {
            try store.setWebPresentation(settings, in: path, user: user, unlocks: identity.unlocks)
        }
        live.pages.publish(.structure, at: try WorksheetPath([path.parts[0]]))
        return .noContent
    }

    app.post("api", "web-unlock") { req async throws -> Response in
        struct Form: Content { let password: String; let csrf: String; let target: String }
        let form = try req.content.decode(Form.self)
        try verify(req, token: form.csrf)
        guard (1...72).contains(form.password.utf8.count) else { throw Abort(.badRequest) }
        let candidates = try WebPresentationRequest.candidates(form.target)
        let identity = try session(req, store: store)
        let (request, hashes) = try await passwordAttempts.attempt(req, target: "web:" + form.target) {
            try await req.application.threadPool.runIfActive {
                try store.unlockWeb(candidates, password: form.password, user: identity.user, unlocks: identity.unlocks)
            }
        }
        req.session.data["document-unlocks"] = identity.unlocks.union(hashes).sorted().joined(separator: "\n")
        return redirect(request.url)
    }

    app.post("api", "unlock", "**") { req async throws -> Response in
        struct Form: Content { let password: String; let csrf: String; let edit: String?; let attachment: String? }
        let form = try req.content.decode(Form.self)
        try verify(req, token: form.csrf)
        let identity = try session(req, store: store)
        let path = try await store.sheetPath(req)
        guard (1...72).contains(form.password.utf8.count) else { throw Abort(.badRequest) }
        let hashes = try await passwordAttempts.attempt(req, target: "sheet:" + path.parts[0]) {
            try await req.application.threadPool.runIfActive { try store.unlock(path, password: form.password, user: identity.user, attachment: form.attachment) }
        }
        req.session.data["document-unlocks"] = identity.unlocks.union(hashes).sorted().joined(separator: "\n")
        if let name = form.attachment { return redirect("/api/attachment/" + path.url + "?name=" + encodeQuery(name)) }
        return redirect((form.edit == "1" ? "/edit/" : "/") + path.url)
    }

    app.post("api", "document", "**") { req async throws -> [String: String] in
        let identity = try session(req, store: store)
        let user = try identity.editor()
        try verify(req, token: req.headers.first(name: "X-CSRF-Token"))
        let path = try await store.sheetPath(req)
        let action = try req.content.decode(DocumentAction.self)
        let result = try await req.application.threadPool.runIfActive { () throws -> WorksheetPath? in
            let result = try live.manage(path, operation: action, user: user, unlocks: identity.unlocks)
            // A projekt átnevezése: a projekt abszolút laplinkjei (`/regi/...`) az új névre.
            if action.action == "rename", action.scope == "project", let result, result.parts[0] != path.parts[0] {
                _ = updateFolderLinks(project: result.parts[0], from: [path.parts[0]], to: [result.parts[0]], identity: identity)
            }
            return result
        }
        return ["path": result?.url ?? ""]
    }

    // Szerkesztők kezelése űrlappal (oldaltérkép, szkript nélkül is): hozzáadás / eltávolítás, utána vissza az
    // oldaltérképre nyitott panellel, így egymás után több fiók kezelhető. Hibánál ugyanide, a hiba szövegével.
    app.post("api", "editors", ":project") { req async throws -> Response in
        struct Form: Content { var name: String; var action: String; var sheet: String?; var csrf: String }
        let identity = try session(req, store: store)
        let user = try identity.editor()
        let form = try req.content.decode(Form.self)
        try verify(req, token: form.csrf)
        guard ["grant", "revoke"].contains(form.action), let raw = req.parameters.get("project") else { throw Abort(.badRequest) }
        let path = try store.sheetPath([raw])
        let sheet = form.sheet.map { "&sheet=" + encodeQuery($0) } ?? ""
        let back = "/" + path.folderURL + "?editors="
        do {
            _ = try await req.application.threadPool.runIfActive {
                try live.manage(path, operation: DocumentAction(scope: "project", action: form.action, value: form.name), user: user, unlocks: identity.unlocks)
            }
        } catch let error as any AbortError where error.status != .internalServerError {
            req.logger.notice("Editor \(form.action) failed: \(error.reason)")
            return redirect(back + encodeQuery("!" + form.name) + sheet + "#sitemap-editors")
        }
        return redirect(back + encodeQuery((form.action == "grant" ? "+" : "-") + form.name) + sheet + "#sitemap-editors")
    }

    // A Projekt beállítások gombjai űrlappal (oldaltérkép, szkript nélkül is): láthatóság, jelszó, zárolás, elrejtés,
    // rögzítés – a projekt főlapján (a projekt szabálya). Utána vissza az oldaltérképre; hibánál `?settings=error`.
    app.post("api", "document-form", ":project") { req async throws -> Response in
        struct Form: Content { var action: String; var value: String?; var sheet: String?; var csrf: String }
        let identity = try session(req, store: store)
        let user = try identity.editor()
        let form = try req.content.decode(Form.self)
        try verify(req, token: form.csrf)
        guard ["mode", "password", "freeze", "hide", "pin"].contains(form.action), let raw = req.parameters.get("project") else { throw Abort(.badRequest) }
        let path = try store.sheetPath([raw])
        let back = "/" + path.folderURL + (form.sheet.map { "?sheet=" + encodeQuery($0) } ?? "")
        let operation = DocumentAction(scope: "project", action: form.action, value: form.action == "password" ? form.value ?? "" : form.value)
        do {
            _ = try await req.application.threadPool.runIfActive { try live.manage(path, operation: operation, user: user, unlocks: identity.unlocks) }
        } catch let error as any AbortError where error.status != .internalServerError {
            req.logger.notice("Project setting \(form.action) failed: \(error.reason)")
            return redirect(back + (back.contains("?") ? "&" : "?") + "settings=error#sitemap-settings")
        }
        return redirect(back + "#sitemap-settings")
    }

    app.post("api", "media", "**") { req async throws -> [String: String] in
        let identity = try session(req, store: store)
        let user = identity.user
        guard user != nil || req.hasSession else { throw Abort(.unauthorized) }
        try verify(req, token: req.headers.first(name: "X-CSRF-Token"))
        let path = try await store.sheetPath(req)
        guard let body = req.body.data, let type = req.headers.first(name: .contentType) else { throw Abort(.badRequest) }
        let bytes = Data(body.readableBytesView)
        let imageName = req.query[String.self, at: "name"]
        let filename = req.query[String.self, at: "filename"]
        let name = try await req.application.threadPool.runIfActive {
            try store.storeMedia(bytes, type: type, imageName: imageName, filename: filename, at: path, user: user, unlocks: identity.unlocks)
        }
        live.pages.publish(.attachments, at: path)
        return ["asset": name]
    }

    app.post("api", "worksheet-file", "**") { req async throws -> [String: String] in
        let identity = try session(req, store: store)
        let user = identity.user
        guard user != nil || req.hasSession else { throw Abort(.unauthorized) }
        try verify(req, token: req.headers.first(name: "X-CSRF-Token"))
        let path = try await store.sheetPath(req)
        guard let name = req.query[String.self, at: "name"], let body = req.body.data else { throw Abort(.badRequest) }
        let bytes = Data(body.readableBytesView)
        let file = try await req.application.threadPool.runIfActive {
            try store.importWorksheet(bytes, named: name, at: path, user: user, unlocks: identity.unlocks)
        }
        live.pages.publish(.structure, at: file)
        return ["path": file.url]
    }

    // Projektcsomag (docs/migration.md): export, valamint import feltöltés → (jelszó) → jóváhagyás lépésekben.
    app.post("api", "package", "export", "**") { req async throws -> Response in
        let identity = try session(req, store: store)
        try verify(req, token: req.headers.first(name: "X-CSRF-Token"))
        let path = try await store.sheetPath(req)
        let options = try req.content.decode(PackageExportRequest.self)
        let file = try await req.application.threadPool.runIfActive {
            try store.exportPackage(path, options: options, user: identity.user, unlocks: identity.unlocks)
        }
        // `?prepare=1`: a csomag a szerveren marad, a válasz a letöltés címe – a böngésző közvetlenül, lemezre tölti le
        // (nem a lap memóriájába), és megszakadás után folytatni tudja. Enélkül a régi működés: a válasz maga a fájl.
        if req.query[String.self, at: "prepare"] == "1" {
            let prepared = try await req.application.threadPool.runIfActive { try store.registerExport(file, path: path, user: identity.user) }
            struct Prepared: Content { let url: String; let name: String; let size: Int64 }
            return try await Prepared(url: "/api/package/download/" + prepared.token + "?name=" + encodeQuery(path.name + ".zip"),
                                      name: path.name + ".zip", size: prepared.size).encodeResponse(for: req)
        }
        let response = try await req.fileio.asyncStreamFile(at: file.path, mediaType: .zip) { _ in
            try? FileManager.default.removeItem(at: file)
        }
        response.headers.replaceOrAdd(name: .cacheControl, value: "no-store")
        response.headers.replaceOrAdd(name: .contentDisposition, value: attachmentDisposition(path.name + ".zip"))
        return response
    }

    app.get("api", "package", "download", ":token") { req async throws -> Response in
        let identity = try session(req, store: store)
        let token = req.parameters.get("token") ?? ""
        let file = try await req.application.threadPool.runIfActive { try store.registeredExport(token, user: identity.user, unlocks: identity.unlocks) }
        let name = req.query[String.self, at: "name"].flatMap { $0.hasSuffix(".zip") && !$0.contains("/") ? $0 : nil } ?? "csomag.zip"
        let response = try await req.fileio.asyncStreamFile(at: file.path, mediaType: .zip)
        response.headers.replaceOrAdd(name: .cacheControl, value: "no-store")
        response.headers.replaceOrAdd(name: .contentDisposition, value: attachmentDisposition(name))
        return response
    }

    // Darabolt, folytatható csomagfeltöltés (ProjectPackage.swift): munkamenet → darabok → befejezés.
    app.post("api", "package", "uploads") { req async throws -> WorksheetStore.PackageUploadState in
        struct Begin: Content { let size: Int64; let target: String? }
        let identity = try session(req, store: store)
        try verify(req, token: req.headers.first(name: "X-CSRF-Token"))
        let body = try req.content.decode(Begin.self)
        let raw = body.target.flatMap { $0.isEmpty ? nil : $0 }
        return try await req.application.threadPool.runIfActive {
            let target = try raw.map { try store.sheetPath(url: $0) }
            return try store.beginPackageUpload(size: body.size, target: target, user: identity.user, unlocks: identity.unlocks)
        }
    }
    app.get("api", "package", "uploads", ":id") { req async throws -> WorksheetStore.PackageUploadState in
        let identity = try session(req, store: store)
        let id = req.parameters.get("id") ?? ""
        return try await req.application.threadPool.runIfActive { try store.packageUploadState(id, user: identity.user) }
    }
    app.on(.PUT, "api", "package", "uploads", ":id", body: .collect(maxSize: "17mb")) { req async throws -> WorksheetStore.PackageUploadState in
        let identity = try session(req, store: store)
        try verify(req, token: req.headers.first(name: "X-CSRF-Token"))
        guard let offset = req.query[Int64.self, at: "offset"], let body = req.body.data else { throw Abort(.badRequest) }
        let id = req.parameters.get("id") ?? ""
        let bytes = Data(body.readableBytesView)
        return try await req.application.threadPool.runIfActive {
            try store.appendPackageUpload(id, offset: offset, bytes: bytes, user: identity.user)
        }
    }
    app.post("api", "package", "uploads", ":id", "finish") { req async throws -> PackageReport in
        let identity = try session(req, store: store)
        try verify(req, token: req.headers.first(name: "X-CSRF-Token"))
        let id = req.parameters.get("id") ?? ""
        return try await req.application.threadPool.runIfActive {
            try store.finishPackageUpload(id, user: identity.user, unlocks: identity.unlocks)
        }
    }
    app.delete("api", "package", "uploads", ":id") { req async throws -> HTTPStatus in
        let identity = try session(req, store: store)
        try verify(req, token: req.headers.first(name: "X-CSRF-Token"))
        let id = req.parameters.get("id") ?? ""
        try await req.application.threadPool.runIfActive { try store.cancelPackageUpload(id, user: identity.user) }
        return .noContent
    }

    // Egyben feltöltött csomag (a felület a darabolt feltöltést használja; ez szkriptekhez marad). A törzs folyamként
    // érkezik: a munkamenet, a CSRF-token és az importálási jog a beolvasás előtt dől el, így jogosulatlan kérés nem
    // foglalhat 200 MB memóriát (CODEX B7).
    @Sendable func uploadPackage(_ req: Request, target: WorksheetPath?) async throws -> PackageReport {
        let identity = try session(req, store: store)
        try verify(req, token: req.headers.first(name: "X-CSRF-Token"))
        try await req.application.threadPool.runIfActive {
            try store.checkImportRights(target, user: identity.user, unlocks: identity.unlocks)
        }
        guard let body = try await req.body.collect(max: 200 * 1024 * 1024).get() else { throw Abort(.badRequest) }
        let bytes = Data(buffer: body)
        return try await req.application.threadPool.runIfActive {
            try store.uploadPackage(bytes, target: target, user: identity.user, unlocks: identity.unlocks)
        }
    }
    app.on(.POST, "api", "package", "upload", body: .stream) { req async throws -> PackageReport in
        try await uploadPackage(req, target: nil)
    }
    app.on(.POST, "api", "package", "upload", "**", body: .stream) { req async throws -> PackageReport in
        try await uploadPackage(req, target: store.sheetPath(req))
    }

    app.post("api", "package", "unlock") { req async throws -> PackageReport in
        let identity = try session(req, store: store)
        try verify(req, token: req.headers.first(name: "X-CSRF-Token"))
        let request = try req.content.decode(PackageUnlock.self)
        return try await passwordAttempts.attempt(req, target: "package:" + request.token) {
            try await req.application.threadPool.runIfActive {
                try store.unlockPackage(request, user: identity.user, unlocks: identity.unlocks)
            }
        }
    }

    app.post("api", "package", "commit") { req async throws -> [String: String] in
        let identity = try session(req, store: store)
        try verify(req, token: req.headers.first(name: "X-CSRF-Token"))
        let request = try req.content.decode(PackageCommit.self)
        let path = try await req.application.threadPool.runIfActive {
            try store.commitPackage(request, user: identity.user, unlocks: identity.unlocks)
        }
        live.pages.publish(.structure, at: path)
        return ["path": path.url]
    }

    app.post("api", "package", "cancel") { req async throws -> HTTPStatus in
        struct Cancel: Content { let token: String }
        let identity = try session(req, store: store)
        try verify(req, token: req.headers.first(name: "X-CSRF-Token"))
        let request = try req.content.decode(Cancel.self)
        try await req.application.threadPool.runIfActive { try store.cancelPackage(request.token, user: identity.user) }
        return .noContent
    }

    // Webarchívum (.web ZIP): a törzs folyamként érkezik, a szerkesztési jog a beolvasás előtt dől el (CODEX B7).
    app.on(.POST, "api", "web-archive", "**", body: .stream) { req async throws -> WebPresentationInfo in
        let identity = try session(req, store: store)
        let user = identity.user
        guard user != nil || req.hasSession else { throw Abort(.unauthorized) }
        try verify(req, token: req.headers.first(name: "X-CSRF-Token"))
        let path = try await store.sheetPath(req)
        guard let name = req.query[String.self, at: "name"] else { throw Abort(.badRequest) }
        try await req.application.threadPool.runIfActive { try store.requireEditable(path, user: user, unlocks: identity.unlocks) }
        guard let body = try await req.body.collect(max: WebArchive.maximumArchive).get() else { throw Abort(.badRequest) }
        let bytes = Data(buffer: body)
        let info = try await req.application.threadPool.runIfActive {
            try store.importWebArchive(bytes, named: name, at: path, user: user, unlocks: identity.unlocks)
        }
        live.pages.publish(.structure, at: path)
        return info
    }

    app.post("api", "web-rename", "**") { req async throws -> [String: String] in
        struct Rename: Content { let reference: String; let name: String }
        let identity = try session(req, store: store)
        let user = identity.user
        guard user != nil || req.hasSession else { throw Abort(.unauthorized) }
        try verify(req, token: req.headers.first(name: "X-CSRF-Token"))
        let path = try await store.sheetPath(req)
        let body = try req.content.decode(Rename.self)
        let reference = try await req.application.threadPool.runIfActive { () throws -> String in
            let others = store.webUsage(body.reference, project: path.parts[0]).filter { $0.sheet != path.url }
            let renamed = try store.renameWeb(body.reference, to: body.name, in: path, user: user, unlocks: identity.unlocks)
            // A többi lap linkjei is az új nevet kapják (a saját lapot a kliens frissíti).
            for usage in others {
                guard let sheet = try? store.sheetPath(url: usage.sheet),
                      var board = try? store.load(sheet, user: user, unlocks: identity.unlocks) else { continue }
                for index in board.nodes.indices where usage.nodes.contains(board.nodes[index].id) {
                    board.nodes[index].link?.target = renamed
                }
                _ = try? live.update(sheet, sheet: board, user: user, client: nil, unlocks: identity.unlocks)
            }
            return renamed
        }
        live.pages.publish(.structure, at: try WorksheetPath([path.parts[0]]))
        return ["reference": reference]
    }

    app.post("api", "web-trash", "**") { req async throws -> HTTPStatus in
        struct Trash: Content { let reference: String }
        let identity = try session(req, store: store)
        let user = try identity.editor()
        try verify(req, token: req.headers.first(name: "X-CSRF-Token"))
        let path = try await store.sheetPath(req)
        let body = try req.content.decode(Trash.self)
        try await req.application.threadPool.runIfActive {
            try store.trashWeb(body.reference, in: path, user: user, unlocks: identity.unlocks)
        }
        live.pages.publish(.structure, at: try WorksheetPath([path.parts[0]]))
        return .noContent
    }

    app.patch("api", "file-public", "**") { req async throws -> HTTPStatus in
        struct Change: Content { let name: String; let publicAccess: Bool }
        let identity = try session(req, store: store)
        try verify(req, token: req.headers.first(name: "X-CSRF-Token"))
        let path = try await store.sheetPath(req)
        let change = try req.content.decode(Change.self)
        try await req.application.threadPool.runIfActive {
            try store.setFilePublic(change.name, publicAccess: change.publicAccess, in: path, user: identity.user, unlocks: identity.unlocks)
        }
        return .noContent
    }

    app.get("api", "usage", "**") { req async throws -> [WorksheetStore.Usage] in
        let identity = try session(req, store: store)
        let path = try await store.sheetPath(req)
        guard let id = req.query[String.self, at: "id"], validSlug(id) else { throw Abort(.badRequest) }
        return try await req.application.threadPool.runIfActive {
            try store.usage(of: id, in: path, user: identity.user, unlocks: identity.unlocks)
        }
    }

    // Közös elem lomtárba: a többi lap rá mutató dobozai törlődnek ("delete") vagy üres dobozzá válnak ("unlink").
    // A saját lap dobozát a kliens törli utána a szokásos mentéssel.
    app.post("api", "release", "**") { req async throws -> [String: [String]] in
        struct Release: Content { let id: String; let mode: String }
        let identity = try session(req, store: store)
        let user = identity.user
        guard user != nil || req.hasSession else { throw Abort(.unauthorized) }
        try verify(req, token: req.headers.first(name: "X-CSRF-Token"))
        let path = try await store.sheetPath(req)
        let body = try req.content.decode(Release.self)
        guard validSlug(body.id), ["delete", "unlink"].contains(body.mode) else { throw Abort(.badRequest) }
        let failed = try await req.application.threadPool.runIfActive { () throws -> [String] in
            var failed: [String] = []
            for usage in try store.usage(of: body.id, in: path, user: user, unlocks: identity.unlocks) where usage.sheet != path.url {
                do {
                    let sheet = try store.sheetPath(url: usage.sheet)
                    var board = try store.load(sheet, user: user, unlocks: identity.unlocks)
                    let ids = Set(usage.nodes)
                    if body.mode == "delete" {
                        board.nodes.removeAll { ids.contains($0.id) }
                        board.edges.removeAll { ids.contains($0.source ?? "") || ids.contains($0.target.node ?? "") }
                    } else {
                        for index in board.nodes.indices where ids.contains(board.nodes[index].id) {
                            let name = board.nodes[index].name
                            board.nodes[index].type = "box"
                            board.nodes[index].file = nil
                            board.nodes[index].link = nil
                            board.nodes[index].text = name + " (lomtárban)"
                        }
                    }
                    _ = try live.update(sheet, sheet: board, user: user, client: nil, unlocks: identity.unlocks)
                } catch { failed.append(usage.title) }
            }
            try store.trashTarget(of: body.id, in: path, user: user, unlocks: identity.unlocks)
            return failed
        }
        live.pages.publish(.attachments, at: path)
        return ["failed": failed]
    }

    app.get("api", "trash", ":project") { req async throws -> [WorksheetStore.TrashEntry] in
        let identity = try session(req, store: store)
        let project = try WorksheetPath([req.parameters.get("project") ?? ""]).parts[0]
        return try await req.application.threadPool.runIfActive {
            try store.trashContents(project, user: identity.user, unlocks: identity.unlocks)
        }
    }

    app.post("api", "trash", ":project") { req async throws -> HTTPStatus in
        struct TrashAction: Content { let action: String; let path: String? }
        let identity = try session(req, store: store)
        try verify(req, token: req.headers.first(name: "X-CSRF-Token"))
        let projectPath = try WorksheetPath([req.parameters.get("project") ?? ""])
        let body = try req.content.decode(TrashAction.self)
        try await req.application.threadPool.runIfActive {
            switch body.action {
            case "restore":
                guard let path = body.path else { throw Abort(.badRequest) }
                try store.restoreTrash(projectPath.parts[0], path: path, user: identity.user, unlocks: identity.unlocks)
            case "empty":
                try store.emptyTrash(projectPath.parts[0], user: identity.user, unlocks: identity.unlocks)
            default: throw Abort(.badRequest)
            }
        }
        live.pages.publish(.structure, at: projectPath)
        return .noContent
    }

    app.post("api", "attachment", "**") { req async throws -> Response in
        let identity = try session(req, store: store)
        let user = identity.user
        guard user != nil || req.hasSession else { throw Abort(.unauthorized) }
        try verify(req, token: req.headers.first(name: "X-CSRF-Token"))
        let path = try await store.sheetPath(req)
        guard let name = req.query[String.self, at: "name"] else { throw Abort(.badRequest) }
        let bytes = req.body.data.map { Data($0.readableBytesView) } ?? Data()
        let asset = try await req.application.threadPool.runIfActive {
            try store.storeAttachment(bytes, named: name, at: path, user: user, unlocks: identity.unlocks)
        }
        live.pages.publish(.attachments, at: path)
        return Response(status: .created, headers: ["X-ThinkNodes-Asset": asset])
    }

    app.put("api", "attachment", "**") { req async throws -> HTTPStatus in
        let identity = try session(req, store: store)
        let user = identity.user
        guard user != nil || req.hasSession else { throw Abort(.unauthorized) }
        try verify(req, token: req.headers.first(name: "X-CSRF-Token"))
        let path = try await store.sheetPath(req)
        guard let name = req.query[String.self, at: "name"] else { throw Abort(.badRequest) }
        let bytes = req.body.data.map { Data($0.readableBytesView) } ?? Data()
        _ = try await req.application.threadPool.runIfActive {
            try store.storeAttachment(bytes, named: name, at: path, user: user, unlocks: identity.unlocks, replaceText: true)
        }
        live.pages.publish(.attachments, at: path)
        return .noContent
    }

    // Szövegfájl mentése a külön ablakos szerkesztőből: a fájl tartalma cserélődik, a doboz `file.rev` számlálója nő
    // (ebből töltik újra a többiek). `rev`: az a változat, amelyből a szerkesztés indult – ha közben más mentett, 409.
    app.on(.PUT, "api", "text-file", "**", body: .collect(maxSize: "13mb")) { req async throws -> [String: Int] in
        let identity = try session(req, store: store)
        let user = identity.user
        guard user != nil || req.hasSession else { throw Abort(.unauthorized) }
        try verify(req, token: req.headers.first(name: "X-CSRF-Token"))
        let path = try await store.sheetPath(req)
        guard let id = req.query[String.self, at: "id"], validSlug(id), let base = req.query[Int.self, at: "rev"] else { throw Abort(.badRequest) }
        let bytes = req.body.data.map { Data($0.readableBytesView) } ?? Data()
        // Laponként egyszerre egy szövegfájl-mentés fut: két párhuzamos mentésnél a vesztes ütközéskor a saját korábbi
        // tartalmát írná vissza a nyertes új tartalmára (CODEX működési hiba). Így a második már az új számlálót látja (409).
        let rev = try await req.application.threadPool.runIfActive { () throws -> Int in try textFileSaves.withLock(path.url) {
            var board = try store.load(path, user: user, unlocks: identity.unlocks)
            guard let index = board.nodes.firstIndex(where: { $0.id == id }), let file = board.nodes[index].file,
                  board.nodes[index].isTextFile, board.nodes[index].type != "table", !file.isCommon,
                  let owner = file.sheet(from: path) else { throw Abort(.notFound) }
            guard (file.rev ?? 0) == base else {
                throw Abort(.conflict, reason: "A fájlt közben más is módosította. Töltsd újra, mielőtt mentesz.")
            }
            // Előbb a fájl, aztán a számláló: a többi kliens a számláló változására tölt újra, addigra az új tartalomnak
            // kell a helyén lennie. Ha a lap mentése nem sikerül (pl. más fogja a dobozt), a régi tartalom visszakerül.
            let previous = try store.attachmentData(owner, named: file.asset, user: user, unlocks: identity.unlocks)
            _ = try store.storeAttachment(bytes, named: file.asset, at: owner, user: user, unlocks: identity.unlocks, replaceText: true)
            board.nodes[index].file?.rev = base + 1
            do { _ = try live.update(path, sheet: board, user: user, client: nil, unlocks: identity.unlocks, ownSelections: true) }
            catch {
                _ = try? store.storeAttachment(previous, named: file.asset, at: owner, user: user, unlocks: identity.unlocks, replaceText: true)
                throw error
            }
            return base + 1
        } }
        live.pages.publish(.attachments, at: path)
        return ["rev": rev]
    }

    // Táblázat doboz (docs/EXCEL.md): forrásfájlból táblázat, forrásfájl figyelése.
    registerTableRoutes(app, store: store, identity: { req in
        let identity = try session(req, store: store)
        guard identity.user != nil || req.hasSession else { throw Abort(.unauthorized) }
        return (identity.user, identity.unlocks)
    }, verify: { req in try verify(req, token: req.headers.first(name: "X-CSRF-Token")) },
       changed: { path in live.pages.publish(.attachments, at: path) })

    @Sendable func browseCommon(_ req: Request) async throws -> BrowseListing {
        _ = try session(req, store: store)
        let folders = req.parameters.getCatchall().map { $0.removingPercentEncoding ?? $0 }
        return try await req.application.threadPool.runIfActive {
            try CommonLibrary.list(folders, publicDirectory: assets)
        }
    }
    app.get("api", "browse-common", use: browseCommon)
    app.get("api", "browse-common", "**", use: browseCommon)

    let linkPreviews = LinkPreviews(root: store.dataRoot, eventLoopGroup: application.eventLoopGroup)
    application.lifecycle.use(LinkPreviewShutdown(previews: linkPreviews))
    // YouTube-doboz bélyegképe (YouTube.swift): a lap mappájában tárolva (`.youtube/`), csak először (és nagyobb méretnél
    // újra) töltődik le. `id`: a videó azonosítója (csak a lapon linkelt videó), `size`: mq / max.
    app.get("api", "youtube", "**") { req async throws -> Response in
        let identity = try session(req, store: store)
        let path = try await store.sheetPath(req)
        let id = req.query[String.self, at: "id"] ?? "", size = req.query[String.self, at: "size"] ?? "mq"
        let (file, exists) = try await req.application.threadPool.runIfActive {
            try store.youtubeThumbnail(path, id: id, size: size, user: identity.user, unlocks: identity.unlocks)
        }
        if !exists {
            guard let data = await linkPreviews.youtubeThumbnail(id: id, size: size) else { throw Abort(.notFound) }
            try await req.application.threadPool.runIfActive { try store.storeYouTubeThumbnail(data, at: file) }
        }
        let response = try await req.fileio.asyncStreamFile(at: file.path)
        response.headers.replaceOrAdd(name: .contentType, value: "image/jpeg")
        response.headers.replaceOrAdd(name: "X-Content-Type-Options", value: "nosniff")
        response.headers.replaceOrAdd(name: .cacheControl, value: "private, max-age=86400")
        return response
    }

    // Külső webcím előnézete: az oldal megosztási képe, vagy kártya (LinkPreview.swift). `live=0`: nem frissít.
    app.get("api", "link-preview") { req async throws -> Response in
        let identity = try session(req, store: store)
        if try await req.application.threadPool.runIfActive({ try store.settings().requireLogin }) && identity.user == nil {
            throw Abort(.unauthorized)
        }
        guard let target = req.query[String.self, at: "url"] else { throw Abort(.badRequest) }
        let (file, meta) = try await linkPreviews.preview(for: target, refresh: req.query[String.self, at: "live"] != "0",
                                                          requester: identity.user?.name ?? req.remoteAddress?.ipAddress ?? "?")
        let response: Response
        if let file, FileManager.default.fileExists(atPath: file.path) {
            response = try await req.fileio.asyncStreamFile(at: file.path)
            let types = ["png": "image/png", "jpg": "image/jpeg", "gif": "image/gif", "webp": "image/webp"]
            response.headers.replaceOrAdd(name: .contentType, value: types[file.pathExtension] ?? "application/octet-stream")
        } else {
            response = Response(status: .ok, body: .init(string: LinkPreviews.card(meta)))
            response.headers.replaceOrAdd(name: .contentType, value: "image/svg+xml")
        }
        response.headers.replaceOrAdd(name: "X-Content-Type-Options", value: "nosniff")
        response.headers.replaceOrAdd(name: "Content-Security-Policy", value: "sandbox; default-src 'none'; style-src 'unsafe-inline'")
        response.headers.replaceOrAdd(name: .cacheControl, value: "private, max-age=3600")
        return response
    }

    app.get("api", "browse", "**") { req async throws -> BrowseListing in
        let identity = try session(req, store: store)
        let path = try await store.sheetPath(req)
        return try await req.application.threadPool.runIfActive {
            try store.browse(path, user: identity.user, unlocks: identity.unlocks)
        }
    }

    app.get("api", "attachment", "**") { req async throws -> Response in
        let identity = try session(req, store: store)
        // A bejelentkezést a store ellenőrzi: publikus fájl bejelentkezés nélkül is letölthető.
        let path = try await store.sheetPath(req)
        guard let name = req.query[String.self, at: "name"] else { throw Abort(.badRequest) }
        let file: URL
        do {
            guard let match = try await req.application.threadPool.runIfActive({
                try store.contents(path, user: identity.user, unlocks: identity.unlocks, named: name).first
            }) else { throw Abort(.notFound) }
            file = match
        } catch let error as any AbortError where error.status == .locked {
            return unlockPage(req, path: path, identity: identity, attachment: name)
        }
        // `highlight=<kiterjesztés>`: a kódfájl vásznon megjelenő eleje színezett HTML-ként (a szerkesztő doboza kéri).
        // 204: a kiterjesztéshez nincs nyelv, vagy a fájl nem szöveg – a doboz színezetlen marad.
        if let ext = req.query[String.self, at: "highlight"] {
            let html = try await req.application.threadPool.runIfActive { () -> String? in
                // Csak a megjelenített eleje olvasódik be (CODEX teljesítmény 6), UTF-8 karakterhatáron lezárva.
                guard let text = utf8Prefix(of: file, characters: filePreviewLimit) else { return nil }
                return highlightedCode(String(text.prefix(filePreviewLimit)), ext: ext)
            }
            guard let html else { return Response(status: .noContent, headers: ["Cache-Control": "no-store"]) }
            let result = response(html, type: "text/html; charset=utf-8")
            result.headers.replaceOrAdd(name: "X-Content-Type-Options", value: "nosniff")
            result.headers.replaceOrAdd(name: "Content-Security-Policy", value: "sandbox; default-src 'none'")
            result.headers.replaceOrAdd(name: .cacheControl, value: "no-store")
            return result
        }
        let result = try await req.fileio.asyncStreamFile(at: file.path)
        result.headers.replaceOrAdd(name: .contentDisposition, value: "attachment; filename*=UTF-8''" + encodeQuery(file.lastPathComponent))
        result.headers.replaceOrAdd(name: .contentType, value: "application/octet-stream")
        if req.query[String.self, at: "inline"] == "1", let mime = canvasAssetType(name) {
            result.headers.replaceOrAdd(name: .contentType, value: mime)
            result.headers.replaceOrAdd(name: .contentDisposition, value: "inline")
            let policy = "sandbox; default-src 'none'"
            let svgSources = "; style-src 'unsafe-inline'; img-src data:; font-src data:"
            result.headers.replaceOrAdd(name: "Content-Security-Policy", value: mime == "image/svg+xml" ? policy + svgSources : policy)
        }
        result.headers.replaceOrAdd(name: "X-Content-Type-Options", value: "nosniff")
        result.headers.replaceOrAdd(name: .cacheControl, value: "no-store")
        return result
    }

    app.get("api", "box-file", "**") { req async throws -> Response in
        let identity = try session(req, store: store)
        let path = try await store.sheetPath(req)
        guard let id = req.query[String.self, at: "id"], validSlug(id) else { throw Abort(.badRequest) }
        let source = try await req.application.threadPool.runIfActive {
            try store.boxFile(path, id: id, user: identity.user, unlocks: identity.unlocks)
        }
        switch source {
        case .disk(let url):
            let result = try await req.fileio.asyncStreamFile(at: url.path)
            result.headers.replaceOrAdd(name: .contentDisposition, value: "attachment; filename*=UTF-8''" + encodeQuery(url.lastPathComponent))
            result.headers.replaceOrAdd(name: .contentType, value: "application/octet-stream")
            result.headers.replaceOrAdd(name: "X-Content-Type-Options", value: "nosniff")
            result.headers.replaceOrAdd(name: .cacheControl, value: "no-store")
            return result
        }
    }

    // A megtekintő keret (docs/sitemap-plan.md 4. pont): az oldaltérkép jobb oldala szkript nélkül. Ha a kérés a mostani
    // állapotot ismeri (`v`: a változáscsatorna állása, `rev`: a lap revíziója), a válasz a lap változásáig, legfeljebb
    // 50 mp-ig vár – szál nem áll, a kérés az eseményhurkon várakozik. Nyugalomban nézőnként 50 mp-enként egy kérés.
    app.get("view-frame", "**") { req async throws -> Response in
        let identity = try session(req, store: store)
        guard let path = try? await store.sheetPath(req) else { return viewFrame(title: "Nincs ilyen munkalap", body: "<p>A munkalap nem található.</p>", refresh: nil) }
        @Sendable func load() async throws -> Worksheet {
            try await req.application.threadPool.runIfActive { try store.load(path, user: identity.user, unlocks: identity.unlocks) }
        }
        let folder = "/" + path.folderURL
        let denied = viewFrame(title: "Nem érhető el", body: "<p>A munkalap nem érhető el. <a href=\"\(folder)\" target=\"_top\">A mappa oldala</a></p>", refresh: nil)
        guard var worksheet = try? await load() else { return denied }
        let subscription = live.pages.subscribe(.viewer(path.url))
        if req.query[String.self, at: "v"].flatMap(UUID.init(uuidString:)) == subscription.version,
           req.query[Int.self, at: "rev"] == worksheet.revision {
            _ = try? await live.pages.wait(subscription, on: req.eventLoop, timeout: 50)
            guard let fresh = try? await load() else { return denied }
            worksheet = fresh
        }
        let mode = siteMode(req)
        let version = live.pages.subscribe(.viewer(path.url)).version
        let next = "/view-frame/\(path.url)?v=\(version)&rev=\(worksheet.revision)\(mode.map { "&mode=" + $0 } ?? "")"
        let picture = "/api/preview/\(path.url)?drawing=1&amp;v=\(worksheet.revision)\(mode.map { "&amp;mode=" + $0 } ?? "")"
        return viewFrame(title: worksheet.title, body: """
            <svg class="background" aria-hidden="true"><rect width="100%" height="100%" fill="\(worksheet.painted(mode: mode).backgroundColor)"/></svg>
            <a href="/\(path.url)" target="_top" title="Megnyitás"><img alt="\(escaped(worksheet.title))" src="\(picture)"></a>
            """, refresh: next)
    }

    @Sendable func worksheetOrPresentation(_ req: Request) async throws -> Response {
        let identity = try session(req, store: store)
        let candidates = try WebPresentationRequest.candidates(req.url.path)
        if !candidates.isEmpty, let result = try await serveWebPresentation(req, candidates: candidates, identity: identity, store: store, webSessions: webSessions) {
            return result
        }
        let raw = req.url.path.split(separator: "/").map { $0.removingPercentEncoding ?? String($0) }
        // Lap, lap nélküli mappa (mappalista) vagy a mappa egy fájlja (közvetlen fájlcím; docs/files-plan.md).
        guard let location = try await req.application.threadPool.runIfActive({ store.locate(raw) }) else {
            if ["api", "export"].contains(raw.first?.lowercased() ?? "") { throw Abort(.notFound) }
            // Az ASCII-névátállítás előtti cím: átirányítás az újra.
            if let moved = try await req.application.threadPool.runIfActive({ store.migratedAddress(raw) }) {
                return redirect("/" + moved.map(WorksheetPath.encodeSegment).joined(separator: "/") + (req.url.query.map { "?" + $0 } ?? ""))
            }
            return missingPage(identity, updates: live.pages.subscribe(.index))
        }
        let listRequested = req.url.query?.split(separator: "&").contains { $0 == "list" || $0.hasPrefix("list=") } == true
        // Címek (docs/sitemap-plan.md 2. pont): a mappa címe a mappa oldaltérképe; a lap címe a szerkesztőt nyitja. A régi
        // mappalista (`?list`) és a régi lapoldal (`?viewer=live|static`, `?note=<doboz>`) megmaradt.
        let legacyView = req.query[String.self, at: "viewer"] != nil || req.query[String.self, at: "note"] != nil
        func sitemap(_ folder: WorksheetPath) async throws -> Response {
            try await sitemapResponse(req, folder: folder, identity: identity, store: store, track: track.track,
                                      updates: live.pages.subscribe(.viewer(folder.folderURL + "/~")))
        }
        let path: WorksheetPath
        switch location {
        case .file(let folder, let name):
            return try await folderFileResponse(req, folder: folder, name: name, identity: identity, store: store)
        case .folder(let folder) where listRequested:
            return try await folderResponse(req, folder: folder, identity: identity, store: store, updates: live.pages.subscribe(.viewer(folder.folderURL + "/~")))
        case .folder(let folder):
            return try await sitemap(folder)
        case .sheet(let sheet) where listRequested:
            return try await folderResponse(req, folder: sheet.folderMain, identity: identity, store: store,
                                            updates: live.pages.subscribe(.viewer(sheet.folderURL + "/~")))
        case .sheet(let sheet):
            let address = raw.map(\.precomposedStringWithCanonicalMapping)
            let query = req.url.query.map { "?" + $0 } ?? ""
            if !legacyView {
                // A mappa címe (a főlapja helyett) az oldaltérkép; a lap kifejezett címe a szerkesztő.
                if address == sheet.parts { return try await sitemap(sheet.folderMain) }
                return redirect("/edit/" + sheet.url + query)
            }
            // A régi lapoldal címe mindig `mappa/lapnév`: bármely más alak arra irányít.
            if address != sheet.parts + [sheet.sheet ?? ""] { return redirect("/" + sheet.url + query) }
            path = sheet
        }
        let updates = live.pages.subscribe(.viewer(path.url))
        let worksheet: Worksheet
        do {
            worksheet = try await req.application.threadPool.runIfActive {
                try store.load(path, user: identity.user, unlocks: identity.unlocks)
            }
        } catch let error as any AbortError where error.status == .notFound {
            return missingPage(identity, updates: live.pages.subscribe(.index))
        } catch let error as any AbortError where error.status == .unauthorized {
            return redirect("/login?next=/" + path.url)
        } catch let error as any AbortError where error.status == .forbidden {
            return accessDeniedPage(identity, updates: live.pages.subscribe(.index))
        } catch let error as any AbortError where error.status == .locked {
            return unlockPage(req, path: path, identity: identity, updates: live.pages.subscribe(.index))
        }
        // A lap oldala alapból a szerver statikus előnézetét mutatja (docs/render-plan.md: a megtekintő félretéve);
        // `?viewer=live`: a régi, élő megtekintő (viewer.js) – nem törlődött, de a rajzolás tervezésében nem szempont.
        let liveViewer = req.query[String.self, at: "viewer"] == "live"
        // Minden fájlművelet a thread poolon fut, nem az event loopon.
        let (access, files, texts, pages) = try await req.application.threadPool.runIfActive {
            let children = try store.list(user: identity.user, childrenOf: path, unlocks: identity.unlocks)
            let access = try store.access(path, sheet: worksheet, user: identity.user, unlocks: identity.unlocks)
            let files = try store.contents(path, user: identity.user, unlocks: identity.unlocks)
            let texts = liveViewer ? try store.fileTexts(path, sheet: worksheet, user: identity.user, unlocks: identity.unlocks, commonDirectory: assets) : [:]
            let pages = try children.map { child in
                (path: child.path, worksheet: child.worksheet,
                 access: try store.access(child.path, sheet: child.worksheet, user: identity.user, unlocks: identity.unlocks))
            }
            return (access, files, texts, pages)
        }
        do {
            return try passivePage(req, path: path, worksheet: worksheet, session: identity, access: access, children: pages, files: files, texts: texts, live: liveViewer, updates: updates)
        } catch let error as any AbortError where error.status == .notFound {
            return missingPage(identity, updates: live.pages.subscribe(.index))
        }
    }
    for depth in 1...11 {
        let prefix = (0..<depth).map { PathComponent.parameter("web-parent-\($0)") }
        let presentation = prefix + [.constant("web"), .parameter("web-name")]
        app.on(.GET, presentation, use: worksheetOrPresentation)
        app.on(.GET, presentation + [.catchall], use: worksheetOrPresentation)
    }
    app.get("**", use: worksheetOrPresentation)

}

/// Értelmezhetetlen cím (pl. kódolatlan `{`, `"` a lekérdezésben: `/edit/lap?tnPerf={"renderer":"dom"}`): a Vapor ilyenkor
/// üres címet kap, és a főoldalt adná 200-zal. Helyette 400 és egy rövid hibaoldal (a kódolt cím működik).
private struct InvalidAddressMiddleware: AsyncMiddleware {
    func respond(to request: Request, chainingTo next: any AsyncResponder) async throws -> Response {
        guard request.url.string.isEmpty else { return try await next.respond(to: request) }
        let page = htmlPage(title: "Hibás cím", body: """
            <main class="shell narrow" data-page-status="bad-address">
              <h1>Hibás cím</h1>
              <p>A cím olyan karaktert tartalmaz, amelyet kódolni kell (pl. <code>{</code>, <code>"</code>, szóköz). Másold be újra a címet, vagy kezdd a főoldalról.</p>
              <p><a href="/">Vissza a főoldalra</a></p>
            </main>
            """)
        page.status = .badRequest
        return page
    }
}

private struct ThinkNodesPublicFiles: AsyncMiddleware {
    let files: FileMiddleware

    init(directory: String) { files = FileMiddleware(publicDirectory: directory, cachePolicy: .noCache) }

    func respond(to request: Request, chainingTo next: any AsyncResponder) async throws -> Response {
        let path = request.url.path
        let decoded = path.removingPercentEncoding ?? path
        if WebPresentationRequest.matches(path) || WebPresentationRequest.matches(decoded) ||
            decoded.split(separator: "/").contains(where: { $0.hasSuffix(".web") }) {
            return try await next.respond(to: request)
        }
        return try await files.respond(to: request, chainingTo: next)
    }
}

private func serveWebPresentation(_ req: Request, candidates: [WebPresentationRequest], identity: SessionInfo, store: WorksheetStore,
                                  webSessions: WebPresentationSessions) async throws -> Response? {
    let sessions = req.application.sessions
    for candidate in candidates {
        do {
            let viewer: SessionInfo
            if let lease = candidate.lease {
                guard let session = webSessions.session(lease: lease, scope: candidate.scope,
                    cookie: req.cookies[WebPresentationSessions.cookieName]?.string),
                    let data = try await sessions.driver.readSession(session, for: req).get() else { throw Abort(.notFound) }
                let user = try authenticatedUser(data, store: store)
                if data["user"] != nil && user == nil { throw Abort(.notFound) }
                viewer = SessionInfo(user: user, unlocks: documentUnlocks(data))
            } else {
                viewer = identity
            }
            if candidate.asset == ["_tn-preview"], req.query[String.self, at: "state"] == "1" {
                guard let state = try await req.application.threadPool.runIfActive({
                    try store.webPreviewState(candidate, user: viewer.user, unlocks: viewer.unlocks)
                }) else { continue }
                let result = response("{\"pending\":\(state.pending),\"version\":\"\(state.version)\"}", type: "application/json")
                result.headers.replaceOrAdd(name: .cacheControl, value: "no-store")
                return result
            }
            guard let (asset, directory, publicRead) = try await req.application.threadPool.runIfActive({
                try store.webAsset(candidate, user: viewer.user, unlocks: viewer.unlocks, size: WebScreenshot.boxSize(width: req.query[Double.self, at: "w"], height: req.query[Double.self, at: "h"]), live: req.query[String.self, at: "live"] != "0")
            }) else { continue }

            guard let asset else {
                let name = escaped(candidate.reference.name)
                return response("""
                    <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 320 200">
                      <rect width="320" height="200" fill="#1f2b38"/>
                      <g fill="none" stroke="#8aa0b6" stroke-width="4" stroke-linecap="round" stroke-linejoin="round">
                        <rect x="110" y="44" width="100" height="72" rx="6"/><path d="M110 60h100"/>
                        <circle cx="120" cy="52" r="1.5"/><circle cx="128" cy="52" r="1.5"/>
                        <path d="M145 76l30 26M175 76l-30 26"/>
                      </g>
                      <text x="160" y="150" fill="#c9d6e3" text-anchor="middle" font-family="sans-serif" font-size="16">Nincs elérhető előnézet</text>
                      <text x="160" y="172" fill="#8aa0b6" text-anchor="middle" font-family="sans-serif" font-size="13">\(name)</text>
                    </svg>
                    """, type: "image/svg+xml")
            }
            let query = req.url.query.map { "?" + $0 } ?? ""
            if directory && !candidate.trailingSlash { return redirect(candidate.url + "/" + query) }
            if asset.isHTML, candidate.mirrored { return redirect(candidate.url + query) }
            guard asset.isHTML else { return try await asset.response(to: req) }
            // Minden HTML oldal tükrözött <base>-t kap, hogy a `../` hivatkozás a projektmappán belül feloldható legyen.
            // Bérlet akkor kell, ha a homokozó (cookie nélkül) magától nem olvashatná: zárt .web, vagy bejelentkezett néző
            // (a projekt többi fájljához). Egyébként a publikus jelölő elég.
            let folders = directory ? candidate.asset : Array(candidate.asset.dropLast())
            guard !publicRead || identity.user != nil, let cookie = req.cookies[sessions.configuration.cookieName] else {
                return try await asset.response(to: req, baseURL: candidate.baseURL(nil, folders: folders))
            }
            let grant = webSessions.issue(session: .init(string: cookie.string), scope: candidate.scope)
            let result = try await asset.response(to: req, baseURL: candidate.baseURL(grant.id, folders: folders))
            if webSessions.requireCookie {
                result.cookies[WebPresentationSessions.cookieName] = .init(string: grant.secret, expires: grant.expires,
                    path: candidate.assetScope(grant.id), isSecure: true, isHTTPOnly: true, sameSite: HTTPCookies.SameSitePolicy.none)
            }
            return result
        } catch let error as any AbortError where error.status == .unauthorized && !candidate.mirrored {
            return redirect("/login?next=" + encodeQuery(candidate.url))
        } catch let error as any AbortError where error.status == .locked && !candidate.mirrored {
            let page = htmlPage(title: "Prezentáció feloldása", body: """
                \(siteHeader(user: identity.user, csrf: identity.csrf))
                <main class="shell narrow"><h1>Prezentáció feloldása</h1>
                  <form class="stack panel" method="post" action="/api/web-unlock">
                    \(csrfInput(token(req)))<input type="hidden" name="target" value="\(escaped(candidate.url))">
                    <label>Prezentáció jelszava<input type="password" name="password" required></label>
                    <button class="button primary">Megnyitás</button>
                  </form>
                </main>
                """)
            page.status = .locked
            return page
        }
    }
    return nil
}

/// Közvetlen fájlcím (docs/files-plan.md 4. szakasz): a böngészőben megnyitható típus (kép, hang, videó, PDF, szöveg)
/// a helyén nyílik meg, a többi letöltésként jön (`?download`: mindig letöltés). A fájl soha nem fut a ThinkNodes címén:
/// a szöveg (a HTML is) `text/plain`, a többi elkülönített (sandbox) dokumentum, tartalomtípus-találgatás nélkül.
private func folderFileResponse(_ req: Request, folder: WorksheetPath, name: String, identity: SessionInfo, store: WorksheetStore) async throws -> Response {
    let file: URL
    do {
        file = try await req.application.threadPool.runIfActive {
            try store.directFile(folder, named: name, user: identity.user, unlocks: identity.unlocks)
        }
    } catch let error as any AbortError where error.status == .unauthorized {
        return redirect("/login?next=" + encodeQuery(req.url.path))
    } catch let error as any AbortError where error.status == .locked {
        return unlockPage(req, path: folder, identity: identity)
    }
    let (mime, inline) = directFileType(name)
    let download = req.url.query?.split(separator: "&").contains { $0 == "download" || $0.hasPrefix("download=") } == true
    let result = try await req.fileio.asyncStreamFile(at: file.path)
    result.headers.replaceOrAdd(name: .contentType, value: inline && !download ? mime : "application/octet-stream")
    result.headers.replaceOrAdd(name: .contentDisposition, value: inline && !download ? "inline" : attachmentDisposition(name))
    result.headers.replaceOrAdd(name: "X-Content-Type-Options", value: "nosniff")
    result.headers.replaceOrAdd(name: .cacheControl, value: "no-store")
    // A PDF-nézőt a böngésző elkülönített (sandbox) dokumentumban nem nyitja meg; a PDF a webcím kódját amúgy sem futtatja.
    if mime != "application/pdf" || download {
        let svg = mime == "image/svg+xml" ? "; style-src 'unsafe-inline'; img-src data:; font-src data:" : ""
        result.headers.replaceOrAdd(name: "Content-Security-Policy", value: "sandbox; default-src 'none'" + svg)
    }
    return result
}

/// Mappalista: a lap nélküli mappa címe, illetve bármely lap `?list` címe (docs/files-plan.md 4. szakasz).
private func folderResponse(_ req: Request, folder: WorksheetPath, identity: SessionInfo, store: WorksheetStore,
                            updates: PageUpdates.Subscription) async throws -> Response {
    let listing: FolderListing
    do {
        listing = try await req.application.threadPool.runIfActive {
            try store.folderListing(folder, user: identity.user, unlocks: identity.unlocks)
        }
    } catch let error as any AbortError where error.status == .unauthorized {
        return redirect("/login?next=" + encodeQuery(req.url.path + (req.url.query.map { "?" + $0 } ?? "")))
    } catch let error as any AbortError where error.status == .forbidden {
        return accessDeniedPage(identity, updates: updates)
    } catch let error as any AbortError where error.status == .locked {
        return unlockPage(req, path: folder, identity: identity, updates: updates)
    }
    return folderPage(req, listing: listing, session: identity, updates: updates)
}

/// Fájlméret magyarul: 940 B, 12,3 KB, 4,5 MB, 1,2 GB (1000-es váltószámmal, mint a Finder).
private func fileSizeText(_ bytes: Int64) -> String {
    guard bytes >= 1000 else { return "\(bytes) B" }
    var value = Double(bytes) / 1000
    for unit in ["KB", "MB", "GB"] {
        if value < 1000 || unit == "GB" {
            let text = value < 10 ? String(format: "%.1f", value) : String(format: "%.0f", value)
            return text.replacingOccurrences(of: ".", with: ",") + " " + unit
        }
        value /= 1000
    }
    return "\(bytes) B"
}

private func folderPage(_ req: Request, listing: FolderListing, session: SessionInfo, updates: PageUpdates.Subscription) -> Response {
    let folder = listing.folder
    let base = "/" + folder.folderURL
    let sheets = listing.sheets.map { item in
        """
        <a class="sub-preview preview-link" data-scope="sheet" data-main="\(item.path.isMain)" \(menuState(item.access.sheetRule)) data-manage="\(item.access.manageable)" href="/\(item.path.url)">
          <strong><span aria-hidden="true">• </span>\(escaped(item.worksheet.title))\(item.path.isMain ? " <small class=\"muted\">(főlap)</small>" : "")</strong>
          <span class="preview-frame">\(item.access.locked ? "<span class=\"locked-preview\">Jelszó szükséges</span>" : "<img loading=\"lazy\" alt=\"\" src=\"/api/preview/\(item.path.url)?v=\(item.worksheet.revision)\">")</span>
          <small>\(escaped(item.path.sheet ?? item.path.name)).thnode · Létrehozó: \(escaped(item.worksheet.creator ?? "ismeretlen"))</small>
        </a>
        """
    }.joined()
    let newCards = listing.access.editable ? [("sheet", "Új munkalap", "plus"), ("folder", "Új mappa", "folder")].map { kind, label, icon in
        "<button type=\"button\" class=\"sub-preview preview-link new-worksheet new-sheet-card\" data-kind=\"\(kind)\"><strong><span aria-hidden=\"true\">• </span>\(label)</strong><span class=\"preview-frame new-sheet-preview\">\(uiIcon(icon))</span><small>&#160;</small></button>"
    }.joined() : ""
    let sheetSection = sheets.isEmpty && newCards.isEmpty ? ""
        : "<section class=\"worksheet-section\"><h2>Munkalapok</h2><div class=\"project-list\" data-current-sheet=\"\(folder.folderURL)\">\(sheets)\(newCards)</div></section>"
    func list(_ title: String, _ items: [String]) -> String {
        items.isEmpty ? "" : "<section class=\"worksheet-section\"><h2>\(title)</h2><ul class=\"worksheet-links\">\(items.joined())</ul></section>"
    }
    let folders = listing.folders.map {
        "<li data-folder-entry=\"\(escaped($0))\"><a href=\"\(base)/\(WorksheetPath.encodeSegment($0))?list\">\(uiIcon("folder"))<span>\(escaped($0))</span></a></li>"
    }
    let webs = listing.webs.map {
        "<li><a href=\"\(base)/web/\(WorksheetPath.encodeSegment($0))/\" target=\"_blank\" rel=\"noopener\">\(uiIcon("website"))<span>\(escaped($0))</span></a></li>"
    }
    let dates = DateFormatter()
    dates.locale = Locale(identifier: "hu_HU")
    dates.dateFormat = "yyyy. MM. dd. HH:mm"
    let files = listing.files.map { file in
        let size = fileSizeText(file.size)
        let details = [size, file.modified.map(dates.string(from:)), file.publicAccess ? "publikus" : nil].compactMap { $0 }.joined(separator: " · ")
        let href = base + "/" + WebPresentationRequest.encodeAsset(file.name)
        return "<li data-file=\"\(escaped(file.name))\" data-public=\"\(file.publicAccess)\"><a href=\"\(href)\" target=\"_blank\" rel=\"noopener\">\(uiIcon("file"))<span>\(escaped(file.name))</span></a> <small class=\"muted\">\(escaped(details))</small> <a class=\"button small\" href=\"\(href)?download\" aria-label=\"Letöltés: \(escaped(file.name))\" title=\"Letöltés\">\(uiIcon("download"))</a></li>"
    }
    let parent = folder.parts.count > 1
        ? "<a class=\"button small\" aria-label=\"Szülőmappa\" title=\"Szülőmappa\" href=\"/\(folder.parts.dropLast().map(WorksheetPath.encodeSegment).joined(separator: "/"))?list\">\(uiIcon("parent-up"))</a>" : ""
    let empty = sheets.isEmpty && folders.isEmpty && webs.isEmpty && files.isEmpty ? "<p class=\"muted\">A mappa üres.</p>" : ""
    // Feltöltés (szerkesztőknek): gomb vagy fájlok ráhúzása a listára (folder-view.js).
    let upload = listing.access.editable
        ? "<button type=\"button\" class=\"button small\" data-upload>\(uiIcon("plus"))Feltöltés</button><input type=\"file\" multiple hidden data-upload-input>" : ""
    return htmlPage(title: folder.name, body: """
        \(siteHeader(path: folder.folderURL, project: folder.name, user: session.user, csrf: session.csrf, canEdit: listing.access.editable, here: "/" + folder.folderURL))
        <script type="module" src="/folder-view.js?v=1"></script>
        <main class="shell folder-view" data-csrf="\(token(req))" data-folder="\(folder.folderURL)" data-editable="\(listing.access.editable)" data-manage="\(listing.access.manageable)">
          <div class="viewer-heading">\(parent)<h1>\(uiIcon("folder")) \(escaped(folder.name))</h1><div class="viewer-heading-credits muted">\(upload) \(escaped(base))</div></div>
          <p class="folder-status" role="status" hidden></p>
          \(empty)\(sheetSection)\(list("Mappák", folders))\(list("Prezentációk", webs))\(list("Fájlok", files))
        </main>
        """, updates: updates)
}

// MARK: Oldaltérkép (docs/sitemap-plan.md)

/// A szerver indulásának jele a képek `ETag`-jében: új szerver (új rajzoló, új témák) után a böngésző újra letölti a rajzot.
private let serverStartTag = String(Int(Date().timeIntervalSince1970), radix: 36)

/// A Log sorai az oldaltérképen: a kérőnek olvasatlan és a kitűzött ticketek (a Log első szekciója), a lomtár nélkül.
private struct SitemapLog: Sendable {
    let tickets: [TicketSummary]
    /// A korlát (12 sor) miatt nem látszó sorok száma.
    let more: Int
    /// A Log összes (nem lomtárban lévő) bejegyzése.
    let total: Int
    /// A sorok rajzához: olvasatlanok, személyek, csoportok, a kérő (TrackRoutes.swift trackRowHTML).
    let context: TrackRowContext
}

/// A mappa oldaltérképe: a mappa címe (`/<projekt>/<mappa>/<almappa>`). Szkript nélkül is teljes; a hibák, mint a
/// mappalistánál (belépés, tiltás, jelszó).
private func sitemapResponse(_ req: Request, folder: WorksheetPath, identity: SessionInfo, store: WorksheetStore, track: TrackStore,
                             updates: PageUpdates.Subscription) async throws -> Response {
    let tree: FolderTree, log: SitemapLog?, aspect: Double?, social: SocialMeta?, labels: [String]
    do {
        (tree, log, aspect, social, labels) = try await req.application.threadPool.runIfActive {
            let tree = try store.folderTree(folder, user: identity.user, unlocks: identity.unlocks)
            let labels = store.folderTitles(folder.parts)
            // A mutatott lap rajzának méretaránya (a megtekintő keret magasságához; szkript nélkül is): a gyorsítótárból.
            let wanted = req.query[String.self, at: "sheet"]?.precomposedStringWithCanonicalMapping
            let shown = wanted.flatMap { name in tree.folders.lazy.flatMap(\.sheets).first { sheetRelative($0.path, to: folder) == name } }
                ?? tree.listing.sheets.first { $0.path.isMain } ?? tree.listing.sheets.first
            let aspect = shown.flatMap { store.cachedPreviewAspect($0.path, mode: siteMode(req)) }
            // Közösségi előnézet csak belépés nélkül is olvasható (publikus) mappán: a mappa fő munkalapjának képével.
            let main = tree.listing.sheets.first { $0.path.isMain } ?? tree.listing.sheets.first
            let social: SocialMeta? = main.flatMap { item in
                guard store.publiclyReadable(item.path), SocialImage.available, let origin = WebAsset.origin(of: req) else { return nil }
                return SocialMeta(title: item.worksheet.title, description: item.worksheet.text.map(plainSummary) ?? "Munkalap a ThinkNodesban.",
                                  url: origin + "/" + folder.folderURL, image: origin + "/api/social/" + item.path.url + "?v=\(item.worksheet.revision)")
            }
            // A Log a memóriában tartott összefoglalókból (nincs ticketenkénti fájlolvasás); ha nem érhető el, kimarad.
            var log: SitemapLog?
            if let access = try? store.trackAccess(folder.parts[0], user: identity.user, unlocks: identity.unlocks),
               let snapshot = try? track.snapshot(access.project, rights: access.rights) {
                let unseen = Set(snapshot.unseen)
                let listed = snapshot.tickets.filter { $0.trashed == nil && ($0.pinned || unseen.contains($0.id)) }
                    .sorted { a, b in a.pinned != b.pinned ? a.pinned : a.updated > b.updated }
                let shown = Array(listed.prefix(12))
                let settings = try? store.settings()
                var people: [String: TrackRowContext.Person] = [:]
                for name in Set(shown.flatMap { [$0.author] + [$0.assignee].compactMap { $0 } }) {
                    people[name] = .init(color: settings?.color(for: name) ?? "#888888", avatar: settings?.preferences?[name]?.avatar ?? 1)
                }
                // A csoportok tagsága csak annak megy ki, aki írhat (docs/AUDIT.md K1); a kérő saját csoportjai a „neked szól” jelhez kellenek.
                let writer = access.rights.write && access.rights.user != nil
                let groups = snapshot.groups.map { group in
                    writer || (snapshot.me.map(group.members.contains) ?? false) ? group : TrackGroup(name: group.name, members: [])
                }
                log = SitemapLog(tickets: shown, more: max(0, listed.count - 12), total: snapshot.tickets.filter { $0.trashed == nil }.count,
                                 context: TrackRowContext(unseen: unseen, people: people, groups: groups, me: snapshot.me,
                                                          linkBase: "/" + WorksheetPath.encodeSegment(folder.parts[0]) + "/log?from=" + encodeQuery("/" + folder.folderURL)))
            }
            return (tree, log, aspect, social, labels)
        }
    } catch let error as any AbortError where error.status == .unauthorized {
        return redirect("/login?next=" + encodeQuery(req.url.path + (req.url.query.map { "?" + $0 } ?? "")))
    } catch let error as any AbortError where error.status == .forbidden {
        return accessDeniedPage(identity, updates: updates)
    } catch let error as any AbortError where error.status == .locked {
        return unlockPage(req, path: folder, identity: identity, updates: updates)
    }
    // A szerkesztők kezeléséhez (a projekt gyökerén, a meghívási joggal): a szerkesztő szerepkörű fiókok.
    let accounts = folder.parts.count == 1 && tree.listing.access.invitable
        ? try await req.application.threadPool.runIfActive { try store.allUsers().filter { $0.role == .editor }.map(\.name) } : []
    // A lapokon használt fájlok (a letölthető fájlok közül a lapra nem tettek jelöléséhez).
    let linked = tree.folders.contains(where: { !$0.files.isEmpty })
        ? try await req.application.threadPool.runIfActive { store.linkedFiles(project: folder.parts[0]) } : []
    return sitemapPage(req, tree: tree, log: log, aspect: aspect, social: social, labels: labels, session: identity, updates: updates,
                       editorAccounts: accounts, linkedFiles: linked)
}

/// A lap leírása egy sorban, a markdown jelei nélkül (közösségi előnézet leírása).
private func plainSummary(_ text: String) -> String {
    text.replacingOccurrences(of: #"(?m)(\*\*|__|~~|`+|^#+\s*|^>\s*|^[-*+]\s+)"#, with: "", options: .regularExpression)
        .replacingOccurrences(of: #"\[([^\]]*)\]\([^)]*\)"#, with: "$1", options: .regularExpression)
        .split(whereSeparator: \.isWhitespace).joined(separator: " ")
}

/// A részfa egy lapjának útvonala a mappához képest (`almappa/lapnév`; a mappa lapjánál a lapnév): a `?sheet=` értéke.
private func sheetRelative(_ path: WorksheetPath, to folder: WorksheetPath) -> String {
    (path.parts.dropFirst(folder.parts.count) + [path.sheet ?? path.name]).joined(separator: "/")
}

private func sitemapPage(_ req: Request, tree: FolderTree, log: SitemapLog?, aspect: Double?, social: SocialMeta? = nil, labels: [String] = [], session: SessionInfo, updates: PageUpdates.Subscription, editorAccounts: [String] = [],
                         linkedFiles: Set<String> = []) -> Response {
    let listing = tree.listing, folder = listing.folder, access = listing.access
    let base = "/" + folder.folderURL
    let mode = siteMode(req)
    // A jobb oldalon mutatott lap: `?sheet=<lap>` – a mappa egy lapja, vagy a részfa egy lapja a mappához mért útvonalával
    // (`almappa/lapnév`); egyébként a mappa főlapja.
    func relative(_ path: WorksheetPath) -> String { sheetRelative(path, to: folder) }
    func viewAddress(_ path: WorksheetPath) -> String { base + "?sheet=" + encodeQuery(relative(path)) }
    let wanted = req.query[String.self, at: "sheet"]?.precomposedStringWithCanonicalMapping
    let current = wanted.flatMap { name in tree.folders.lazy.flatMap(\.sheets).first { relative($0.path) == name } }
        ?? listing.sheets.first { $0.path.isMain } ?? listing.sheets.first
    let dates = DateFormatter()
    dates.locale = Locale(identifier: "hu_HU")
    dates.dateFormat = "yyyy. MM. dd. HH:mm"

    // Fa: mappánként a lapok kártyái (a meglévő kártyaforma és jelzők: a helyi menüt a cards.js adja), a prezentációk,
    // majd az almappák – `<details>`-ben, így szkript nélkül is összecsukhatók.
    // A kártya címe: a nem kijelölt lapé a megtekintése (`?sheet=`: ez lesz a jobb oldalon mutatott lap), a kijelölté a lap
    // címe (szerkesztő) – így szkript nélkül az első kattintás kijelöl, a második megnyit. Szkripttel (sitemap.js) a
    // kijelölés helyben történik, a dupla kattintás megnyit. A lap útvonala a `data-path`-ban (a helyi menü ezt használja).
    func card(_ item: FolderListing.Sheet) -> String {
        let here = item.path.url == current?.path.url
        // Az almappa főlapjának kártyáján a mappa adatai (a helyi menüben: Mappa átnevezése / lomtárba).
        let folderTitle = tree.folders.first { $0.folder.parts == item.path.parts }?.title ?? item.path.parts.last!
        let folderData = item.path.isMain && item.path.parts.count > folder.parts.count
            ? "data-folder-title=\"\(escaped(folderTitle))\" data-folder-name=\"\(escaped(item.path.parts.last!))\" data-folder-parent=\"\(item.path.parts.dropLast().map(WorksheetPath.encodeSegment).joined(separator: "/"))\"" : ""
        // Az átnevezés kezdőértéke: a lap címe (a mappáé a beállításfájlból jön, a fában).
        let titleData = "data-title=\"\(escaped(item.worksheet.title))\""
        let picture = item.access.locked ? "<span class=\"locked-preview\">Jelszó szükséges</span>"
            : "<img loading=\"lazy\" alt=\"\" src=\"/api/preview/\(item.path.url)?v=\(item.worksheet.revision)\">"
        return """
            <li class="tree-sheet\(here ? " is-current" : "")">
              <a class="sub-preview preview-link" data-scope="sheet" data-main="\(item.path.isMain)" data-path="\(item.path.url)" \(titleData) \(folderData) \(menuState(item.access.sheetRule)) data-manage="\(item.access.manageable)"\(here ? " aria-current=\"true\"" : "") href="\(here ? "/" + item.path.url : escaped(viewAddress(item.path)))" title="\(here ? "Megnyitás a szerkesztőben" : "Megtekintés (még egy kattintás vagy dupla kattintás: szerkesztő)")">
                <strong><span aria-hidden="true">• </span>\(escaped(item.worksheet.title))\(item.path.isMain ? " <small class=\"muted\">(főlap)</small>" : "")</strong>
                <span class="preview-frame">\(picture)</span>
              </a>
            </li>
            """
    }
    func branch(_ node: FolderTree, root: Bool) -> String {
        let list = node.listing, url = list.folder.folderURL
        let sheets = list.sheets.isEmpty ? "" : "<ul class=\"tree-sheets\" data-current-sheet=\"\(url)\">\(list.sheets.map(card).joined())</ul>"
        // A mappa prezentációi (a fában csak a név).
        let webItems: [String] = list.webs.map {
            "<li><a href=\"/\(url)/web/\(WorksheetPath.encodeSegment($0))/\" target=\"_blank\" rel=\"noopener\">\(uiIcon("website"))<span>\(escaped($0))</span></a></li>"
        }
        // A mappa fájljai itt nem szerepelnek (csak a jobb oldali letölthető fájlok között).
        let webs: String = webItems.isEmpty ? "" : "<ul class=\"worksheet-links tree-webs\">" + webItems.joined() + "</ul>"
        let subfolders = node.children.map { branch($0, root: false) }.joined()
        if root {
            // A mappa kezelése: a mappa lapjai alatt, az almappák fölött.
            var tools = [buttonLink(base + "?list", "Mappa kezelése", symbol: "folder", classes: "button small")]
            if access.editable {
                tools.append("<button type=\"button\" class=\"button small new-worksheet\" data-kind=\"sheet\">\(uiIcon("plus"))Új munkalap</button>")
                tools.append("<button type=\"button\" class=\"button small new-worksheet\" data-kind=\"folder\">\(uiIcon("folder"))Új mappa</button>")
            }
            let empty = sheets.isEmpty && webs.isEmpty && subfolders.isEmpty ? "<p class=\"muted\">A mappában nincs munkalap és almappa.</p>" : ""
            return sheets + webs + empty + "<div class=\"sitemap-actions tree-tools\" data-current-sheet=\"\(folder.folderURL)\">\(tools.joined())</div>" + subfolders
        }
        let inner = sheets + webs + subfolders
        let count = list.sheets.count
        return """
            <details class="tree-folder" open>
              <summary><a href="/\(url)">\(uiIcon("folder"))<span>\(escaped(list.title ?? list.folder.name))</span></a> <small class="muted">\(count == 0 ? "nincs lap" : "\(count) lap")\(list.files.isEmpty ? "" : ", \(list.files.count) fájl")</small></summary>
              <div class="tree-children">\(inner.isEmpty ? "<p class=\"muted\">\(list.files.isEmpty ? "Üres mappa." : "Csak fájlok: \(list.files.count) (a letölthető fájlok között).")</p>" : inner)</div>
            </details>
            """
    }
    let omitted = tree.omitted > 0 ? "<p class=\"muted\">… és még \(tree.omitted) almappa: a saját oldalukon láthatók.</p>" : ""
    let treeSection = "<section class=\"sitemap-section sitemap-tree\" data-sitemap-tree><h2>Oldaltérkép</h2>\(branch(tree, root: true))\(omitted)</section>"

    // Log: az olvasatlan és a kitűzött ticketek; a link a Log oldalán nyitja meg a ticketet (`#<sorszám>`). A sor ugyanaz a
    // HTML, amit a Log oldala használ (TrackRoutes.swift trackRowHTML): egy helyen készül, a stílusa is közös.
    let project = WorksheetPath.encodeSegment(folder.parts[0])
    let logSection: String
    if let log {
        let rows = log.tickets.map { trackRowHTML($0, log.context) }.joined()
        let more = log.more > 0 ? "<p class=\"muted\">… és még \(log.more) bejegyzés a Logban.</p>" : ""
        logSection = """
            <section class="sitemap-section sitemap-log" data-sitemap-log>
              <h2><a href="/\(project)/log?from=\(encodeQuery("/" + folder.folderURL))">Log</a> <small class="muted">olvasatlan és kitűzött: \(log.tickets.count) látható · összesen \(log.total)</small></h2>
              \(rows.isEmpty ? "<p class=\"muted\">Nincs olvasatlan vagy kitűzött bejegyzés.</p>" : "<ol class=\"track-list\">\(rows)</ol>")\(more)
            </section>
            """
    } else {
        logSection = ""
    }

    // Jobb oldal: az aktuális lap megtekintő módban. Szkript nélkül a megtekintő keret (`/view-frame/…`) frissíti magát;
    // szkripttel a sitemap.js sima képet tesz a helyére, és az oldal változásfigyelése cseréli.
    let viewSection: String
    if let current, !current.access.locked {
        let sheet = current.worksheet, url = current.path.url
        let source = "/api/preview/\(url)?drawing=1&v=\(sheet.revision)\(mode.map { "&mode=" + $0 } ?? "")"
        // A keret a rajz méretarányát veszi fel (szélesség 1000, a magasság arányos; a stílus-attribútum tiltott, ezért egy
        // `viewBox`-os SVG adja a magasságot). Ismeretlen aránynál 16 : 10; a nagyon keskeny / magas rajz 1 : 3 és 3 : 1 közé szorítva.
        let ratio = min(3, max(1.0 / 3, aspect ?? 1.6))
        let ratioBox = "1000 \(Int((1000 / ratio).rounded()))"
        let open = "/" + url
        let exports = [("svg", "SVG"), ("thnode", "ThinkNodes"), ("text", "Text")].map { format, title in
            buttonLink("/export/" + format + "/" + url, title, symbol: "download", classes: "button small")
        }.joined()
        let introduction = sheet.text.map { githubMarkdownHTML($0, hardBreaks: true) } ?? ""
        let notes = introduction.isEmpty ? "" :
            "<div class=\"sitemap-notes formatted-text md-github\(sheet.textJustified == true ? " justified-text" : "")\">\(introduction)</div>"
        viewSection = """
            <aside class="sitemap-view" data-sitemap-view aria-label="Az aktuális munkalap">
              <div class="sitemap-view-head">
                <h2><span aria-hidden="true">• </span>\(escaped(sheet.title))</h2>
              </div>
              <div class="sitemap-frame panel" data-view-src="\(escaped(source))" data-view-href="\(escaped(open))" data-view-title="\(escaped(sheet.title))" data-view-ratio="\(ratioBox)">
                <svg class="sitemap-sizer" aria-hidden="true" viewBox="0 0 \(ratioBox)"></svg>
                <svg class="canvas-background" aria-hidden="true"><rect width="100%" height="100%" fill="\(sheet.painted(mode: mode).backgroundColor)"/></svg>
                <noscript><iframe class="sitemap-iframe" title="\(escaped(sheet.title))" src="/view-frame/\(url)\(mode.map { "?mode=" + $0 } ?? "")"></iframe></noscript>
              </div>
              <div class="sitemap-view-foot">
                \(buttonLink(open, current.access.editable ? "Szerkesztés" : "Megnyitás", symbol: "edit", classes: "button small"))
                <nav class="sitemap-downloads" aria-label="Letöltések">\(exports)</nav>
              </div>
              \(notes)
            </aside>
            """
    } else if current != nil {
        viewSection = "<aside class=\"sitemap-view\" data-sitemap-view><p class=\"muted panel sitemap-empty\">A munkalaphoz jelszó szükséges.</p></aside>"
    } else {
        viewSection = "<aside class=\"sitemap-view\" data-sitemap-view><p class=\"muted panel sitemap-empty\">Ebben a mappában nincs munkalap.</p></aside>"
    }

    // Letölthető fájlok a megtekintő alatt, két részben: fölül a mutatott lap mappájának fájljai, alatta (vonallal
    // elválasztva) a részfa összes többi fájlja, az útvonalukkal. Minden fájl a közvetlen címével.
    let fileLimit = 600
    let ownFolder = current?.path.folderMain.folderURL ?? folder.folderURL
    var ownRows: [String] = [], otherRows: [String] = [], fileCount = 0
    for list in tree.folders {
        let url = list.folder.folderURL
        let place = list.folder.parts.dropFirst(folder.parts.count).joined(separator: "/")
        for file in list.files {
            fileCount += 1
            guard ownRows.count + otherRows.count < fileLimit else { continue }
            let href = "/" + url + "/" + WebPresentationRequest.encodeAsset(file.name)
            let date = file.modified.map(dates.string(from:)) ?? ""
            let size = [fileSizeText(file.size), file.publicAccess ? "publikus" : nil].compactMap { $0 }.joined(separator: " · ")
            let own = url == ownFolder
            // Egy sor: balra a név, utána a dátum és a méret, a végén az útvonal (a többi mappa fájljainál) – rácsban, így
            // az oszlopok soronként egy vonalba esnek.
            // A saját mappa soraiban üres útvonal-cella: a két rész egy rácsban van, az oszlopok egy vonalba esnek.
            let pathCell = own ? "<span class=\"file-path\"></span>" : "<a class=\"file-path muted\" href=\"/\(url)\">\(escaped(place.isEmpty ? folder.name : place))/</a>"
            // Egyik lapon sincs rajta (nincs doboza, és nem előnézeti kép): jelölve.
            let unlinked = !linkedFiles.contains(url + "/" + file.name)
            let mark = unlinked ? "<span class=\"file-unlinked\" title=\"Egyik lapon sincs rajta\">nincs lapon</span>" : ""
            let row = "<li\(unlinked ? " class=\"is-unlinked\"" : "")><a class=\"file-name\" href=\"\(href)\" target=\"_blank\" rel=\"noopener\">\(uiIcon("file"))<span>\(escaped(file.name))</span>\(mark)</a><small class=\"file-meta file-date muted\">\(escaped(date))</small><small class=\"file-meta file-size muted\">\(escaped(size))</small>\(pathCell)</li>"
            if own { ownRows.append(row) } else { otherRows.append(row) }
        }
    }
    let shownFiles = ownRows.count + otherRows.count
    let filesMore = fileCount > shownFiles ? "<p class=\"muted\">… és még \(fileCount - shownFiles) fájl az almappák oldalán.</p>" : ""
    let ownName = (current?.path.folderMain ?? folder).name
    let filesSection = """
        <section class="sitemap-section sitemap-files" data-sitemap-files>
          <h2>Letölthető fájlok <small class="muted">\(fileCount)</small></h2>
          <ul class="file-grid with-path">
            <li class="file-group"><h3>\(uiIcon("folder"))\(escaped(ownName)) <small class="muted">\(ownRows.count)</small></h3></li>
            \(ownRows.isEmpty ? "<li class=\"file-group muted\">Ebben a mappában nincs fájl.</li>" : ownRows.joined())
            \(otherRows.isEmpty ? "" : "<li class=\"file-group file-group-rule\"><h3>A többi mappa fájljai <small class=\"muted\">\(otherRows.count)</small></h3></li>" + otherRows.joined())
          </ul>\(filesMore)
        </section>
        """

    // Projekt beállítások: a projekt állapota (szkript nélkül is olvasható) és – a projekt gyökerének oldalán, kezelési
    // joggal – a beállító gombok (a kártyák helyi menüjének műveletei: cards.js `data-document-action`). Almappán az állapot
    // és egy link a projekt oldalára. A szerkesztők neve csak annak megy ki, aki kezelheti őket.
    let rule = access.projectRule
    let atRoot = folder.parts.count == 1, controls = atRoot && access.manageable
    // Soronként: kezelőnek balra a gomb és utána az állapot (`[Elrejtés] Látható` – a gomb maga mondja, mire való, külön
    // címke nincs); a többieknek a beállítás neve és az állapota.
    func setting(_ label: String, _ state: String, _ button: String = "") -> String {
        let head = controls ? "<span class=\"setting-control\">\(button)</span>" : "<span class=\"setting-label\">\(label)</span>"
        return "<div class=\"setting-row\" role=\"listitem\">\(head)<span class=\"setting-state\">\(escaped(state))</span></div>"
    }
    // A beállító gombok sima űrlapok (JavaScript nélkül is működnek; a szerver visszairányít ide); szkripttel a
    // sitemap.js újratöltés nélkül küldi el őket, és csak az oldal részeit cseréli.
    let settingsTarget = "/api/document-form/" + WorksheetPath.encodeSegment(folder.parts[0])
    let sheetField = req.query[String.self, at: "sheet"].map { "<input type=\"hidden\" name=\"sheet\" value=\"\(escaped($0))\">" } ?? ""
    func action(_ label: String, _ action: String, _ value: String? = nil, icon: String) -> String {
        "<form method=\"post\" action=\"\(settingsTarget)\" class=\"setting-form\">\(csrfInput(token(req)))\(sheetField)<input type=\"hidden\" name=\"action\" value=\"\(action)\">\(value.map { "<input type=\"hidden\" name=\"value\" value=\"\(escaped($0))\">" } ?? "")<button type=\"submit\" class=\"button small\" data-document-action=\"\(action)\">\(uiIcon(icon))\(label)</button></form>"
    }
    // Jelszó beállítása: lenyíló kis űrlap a jelszómezővel.
    let passwordForm = """
        <details class="setting-password"><summary class="button small" data-document-action="password">\(uiIcon("lock"))Jelszó beállítása</summary>\
        <form method="post" action="\(settingsTarget)" class="setting-password-form">\(csrfInput(token(req)))\(sheetField)<input type="hidden" name="action" value="password">\
        <input type="password" name="value" required maxlength="72" autocomplete="new-password" aria-label="Új jelszó" placeholder="Új jelszó">\
        <button type="submit" class="button small primary">\(uiIcon("save"))Mentés</button></form></details>
        """
    let isPublic = rule.guestReadable == true
    var rows = [
        setting("Láthatóság", isPublic ? "Nyilvános: belépés nélkül is olvasható" : "Belső: csak a tagok látják",
                isPublic ? action("Belső mód", "mode", "internal", icon: "folder") : action("Nyilvános mód", "mode", "public", icon: "butterfly")),
        setting("Jelszó", access.protectedByPassword ? "Jelszóval védett" : "Nincs jelszó",
                access.protectedByPassword ? action("Jelszó feloldása", "password", "", icon: "unlock") : passwordForm),
        setting("Szerkesztés", access.frozen ? "Zárolva (csak a tulajdonos és az admin szerkeszthet)" : "Szabad",
                action(access.frozen ? "Szerkesztés feloldása" : "Szerkesztés zárolása", "freeze", icon: "hand")),
        setting("Főoldalon", access.hidden ? "Rejtett a főoldalon" : "Látható a főoldalon",
                action(access.hidden ? "Megjelenítés" : "Elrejtés", "hide", icon: "eye")),
        setting("Rögzítés", rule.pinned == true ? "Elöl rögzítve a főoldalon" : "Nincs rögzítve",
                action(rule.pinned == true ? "Rögzítés feloldása" : "Rögzítés elöl", "pin", icon: "pin")),
    ]
    // A létrehozó és a szerkesztők: a beállító gomboknál a Szerkesztők kezelése mellett (lent), máshol (almappa) sorként.
    let ownerName = rule.owner ?? "—"
    let editorNames = access.editorNames.filter { $0 != rule.owner }
    let people = "<span class=\"editor-people\">Létrehozó: <strong>\(escaped(ownerName))</strong> · Szerkesztők: \(editorNames.isEmpty ? "—" : editorNames.map(escaped).joined(separator: ", "))</span>"
    if access.manageable && !controls {
        rows.insert(setting("Tulajdonos", ownerName), at: 0)
        rows.insert(setting("Szerkesztők", editorNames.isEmpty ? "—" : editorNames.joined(separator: ", ")), at: 1)
    }
    let realUser = session.user != nil && session.user?.role != .guest
    var actions: [String] = []
    // A szerkesztők kezelése (a projekt létrehozója és az admin): lenyitható panel a beállítások alján, soronként egy
    // fiók és egy űrlapgomb (Hozzáadás / Eltávolítás). Szkript nélkül működik: a gomb elküldi az űrlapot, a szerver
    // visszairányít ide (`?editors=1`), és a panel nyitva marad – egymás után több fiók is kezelhető.
    var editorManager = ""
    if atRoot && access.invitable {
        let owner = rule.owner
        let members = access.editorNames.filter { $0 != owner }
        let others = editorAccounts.filter { $0 != owner && !members.contains($0) }.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        let back = sheetField
        func row(_ name: String, member: Bool) -> String {
            let label = member ? "Eltávolítás" : "Hozzáadás"
            return """
                <li class="editor-membership\(member ? " is-member" : "")"><span class="editor-name">\(uiIcon(member ? "edit" : "users"))\(escaped(name))</span>\
                <form method="post" action="/api/editors/\(WorksheetPath.encodeSegment(folder.parts[0]))">\(csrfInput(token(req)))\(back)\
                <input type="hidden" name="name" value="\(escaped(name))"><input type="hidden" name="action" value="\(member ? "revoke" : "grant")">\
                <button class="button small\(member ? "" : " primary")" type="submit" aria-label="\(label) · \(escaped(name))">\(uiIcon(member ? "close" : "plus"))\(label)</button></form></li>
                """
        }
        let list = members.map { row($0, member: true) } + others.map { row($0, member: false) }
        let open = req.query[String.self, at: "editors"] != nil
        // Az előző művelet eredménye (`?editors=+név`, `-név`, hibánál `!név`); a szöveg rögzített, csak a név jön a címből.
        let notice = req.query[String.self, at: "editors"].flatMap { value -> String? in
            guard let mark = value.first, "+-!".contains(mark) else { return nil }
            let name = escaped(String(value.dropFirst().prefix(64)))
            if mark == "!" { return "<p class=\"error\" role=\"alert\">\(name): a módosítás nem sikerült (csak szerkesztő szerepkörű fiók adható hozzá).</p>" }
            return "<p class=\"editor-notice\" role=\"status\">\(name) \(mark == "+" ? "hozzáadva a szerkesztőkhöz" : "eltávolítva a szerkesztők közül").</p>"
        } ?? ""
        editorManager = """
            <details class="editor-manager" id="sitemap-editors" data-editor-manager\(open ? " open" : "")>
              <summary><span class="button small">\(uiIcon("users"))Szerkesztők kezelése</span>\(people)</summary>
              <div class="editor-manager-body">
                \(notice)
                \(list.isEmpty ? "<p class=\"muted\">Nincs hozzáadható szerkesztő szerepkörű fiók.</p>" : "<ul class=\"editor-list\">\(list.joined())</ul>")
                <p class="muted editor-hint">Csak szerkesztő szerepkörű fiók adható hozzá; szerepkört az adminisztrátor ad.</p>
              </div>
            </details>
            """
    }
    if controls && !access.invitable { editorManager = "<p class=\"editor-manager\">\(people)</p>" }
    // A projekt letöltése a szekció legalján.
    let download = access.manageable && realUser
        ? "<div class=\"sitemap-actions sitemap-download\"><button type=\"button\" class=\"button small\" data-package-export>\(uiIcon("download"))Projekt letöltése (.zip)</button></div>" : ""
    if !atRoot { actions.append(buttonLink("/" + WorksheetPath.encodeSegment(folder.parts[0]), "A projekt beállításai", symbol: "settings", classes: "button small")) }
    // A kártyák menüjének és a gomboknak a mappa (illetve a mutatott lap) adatai; a szerkesztők neve csak a kezelőnek megy ki.
    let document = "<a hidden data-current-document data-title=\"\(escaped(listing.title ?? current?.worksheet.title ?? folder.name))\" data-scope=\"\(atRoot ? "project" : "sheet")\" data-main=\"true\" \(access.manageable ? editorMembership(access) : "") \(menuState(access.sheetRule)) data-manage=\"\(access.manageable)\" href=\"/\(current?.path.url ?? folder.folderURL)\">Mappa</a>"
    let settingsSection = """
        <section class="sitemap-section sitemap-settings" id="sitemap-settings" data-sitemap-settings>
          <h2>Projekt beállítások</h2>
          \(req.query[String.self, at: "settings"] == "error" ? "<p class=\"error\" role=\"alert\">A beállítás nem sikerült.</p>" : "")
          \(actions.isEmpty ? "" : "<div class=\"sitemap-actions\">\(actions.joined())</div>")
          <div class="setting-list\(controls ? " with-controls" : "")" role="list">\(rows.joined())</div>
          \(editorManager)
          \(download)
        </section>
        """

    // Fel: a szülőmappa oldaltérképe – a közös fejlécben (Pages.swift siteHeader `up`), mint minden oldalon.
    let parentFolder = folder.parts.count > 1 ? "/" + folder.parts.dropLast().map(WorksheetPath.encodeSegment).joined(separator: "/") : nil
    return htmlPage(title: folder.name, body: """
        \(siteHeader(path: folder.folderURL, project: folder.name, user: session.user, csrf: session.csrf, canEdit: access.editable, up: parentFolder, labels: labels))
        <script type="module" src="/sitemap.js?v=8"></script>
        <main class="shell sitemap" id="sitemap" data-csrf="\(token(req))" data-folder="\(folder.folderURL)" data-editable="\(access.editable)" data-manage="\(access.manageable)" data-member="\(session.user != nil)">
          \(document)
          <div class="viewer-heading"><h1>\(uiIcon("folder")) \(escaped(listing.title ?? folder.name))</h1></div>
          <div class="sitemap-columns">
            <div class="sitemap-main">\(logSection)\(treeSection)</div>
            <div class="sitemap-side">\(viewSection)\(settingsSection)\(filesSection)</div>
          </div>
        </main>
        """, updates: updates, social: social)
}

/// A megtekintő keret dokumentuma (docs/sitemap-plan.md 4. pont): a lap képe és egy `refresh`, amely a keretet a következő
/// (a szerver által a változásig visszatartott) kérésre viszi. Szkript nincs benne; a kép a szerkesztőre mutat.
private func viewFrame(title: String, body: String, refresh: String?) -> Response {
    let result = Response(status: .ok, headers: [
        "Content-Type": "text/html; charset=utf-8", "Cache-Control": "no-store", "X-Content-Type-Options": "nosniff",
        "Content-Security-Policy": "default-src 'none'; style-src 'self'; img-src 'self'; base-uri 'none'; form-action 'none'; frame-ancestors 'self'",
    ])
    result.body = .init(string: """
        <!doctype html>
        <html lang="hu">
        <head>
          <meta charset="utf-8">
          \(refresh.map { "<meta http-equiv=\"refresh\" content=\"1;url=\(escaped($0))\">" } ?? "")
          <title>\(escaped(title))</title>
          <link rel="stylesheet" href="/view-frame.css?v=1">
        </head>
        <body>\(body)</body>
        </html>
        """)
    return result
}

private func unlockPage(_ req: Request, path: WorksheetPath, identity: SessionInfo, editing: Bool = false, attachment: String? = nil, updates: PageUpdates.Subscription? = nil) -> Response {
    htmlPage(title: "Jelszó szükséges", body: """
        \(siteHeader(user: identity.user, csrf: identity.csrf))
        <main class="shell narrow" data-page-status="locked"><h1>Jelszó szükséges</h1>
          <form class="stack panel" method="post" action="/api/unlock/\(path.url)">
            \(csrfInput(token(req)))<input type="hidden" name="edit" value="\(editing ? "1" : "0")">
            \(attachment.map { "<input type=\"hidden\" name=\"attachment\" value=\"\(escaped($0))\">" } ?? "")
            <label>Munkalap jelszava<input type="password" name="password" required></label>
            <button class="button primary">Megnyitás</button>
          </form>
        </main>
        \(updates == nil ? "" : statusUpdatesScript)
        """, updates: updates)
}

private func etag(_ revision: Int) -> String { "\"\(revision)\"" }

private func worksheetResponse(_ worksheet: Worksheet, filename: String? = nil) throws -> Response {
    let encoder = JSONEncoder()
    // A letöltött .thnode fájl olvasható (formázott); az API-válasz tömör, mert azt csak a szerkesztő olvassa (docs/PLAN.md A1).
    encoder.outputFormatting = filename == nil ? [.withoutEscapingSlashes] : [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    let json = String(decoding: try encoder.encode(worksheet), as: UTF8.self) + "\n"
    let result = response(json, type: "application/json; charset=utf-8", filename: filename)
    result.headers.replaceOrAdd(name: .eTag, value: etag(worksheet.revision))
    return result
}

private struct ProjectCard: Sendable {
    let path: WorksheetPath
    let worksheet: Worksheet
    let access: DocumentAccess
    let count: Int
    /// A projekt megjelenített neve (a mappa `title`-je); átnevezés után eltérhet a főlap címétől.
    let title: String
}

private func menuState(_ rule: DocumentPolicy) -> String {
    "data-pinned=\"\(rule.pinned == true)\" data-hidden=\"\(rule.hidden == true)\" data-frozen=\"\(rule.frozen == true)\" data-password=\"\(rule.passwordHash != nil)\" data-public=\"\(rule.guestReadable == true)\""
}

private func editorMembership(_ access: DocumentAccess) -> String {
    let editors = access.editorNames.filter { $0 != access.sheetRule.owner }
    return "data-editors=\"\(escaped(editors.joined(separator: " ")))\" data-owner=\"\(escaped(access.sheetRule.owner ?? ""))\" data-invite=\"\(access.invitable)\""
}

private func credits(_ sheet: Worksheet, _ access: DocumentAccess) -> String {
    let names = access.editorNames.filter { $0 != access.sheetRule.owner }.map(escaped).joined(separator: ", ")
    return "<div class=\"card-meta\">Létrehozó: \(escaped(sheet.creator ?? "ismeretlen"))</div><div class=\"card-meta\">Szerkesztők: \(names.isEmpty ? "—" : names)</div>"
}

private func projectBadges(_ access: DocumentAccess) -> String {
    let states = [(access.projectRule.pinned == true, "pin", "Rögzítve elöl"), (access.protectedByPassword, "lock", "Jelszóval védett"), (access.hidden, "eye", "Rejtett"),
                  (access.frozen, "hand", "Zárolt szerkesztés"), (access.projectRule.guestReadable == true, "butterfly", "Nyilvános")]
    return states.filter { $0.0 }.map { _, icon, label in
        "<span role=\"img\" aria-label=\"\(label)\" title=\"\(label)\">\(uiIcon(icon))</span>"
    }.joined()
}

private func indexPage(_ items: [ProjectCard], folders: [(path: WorksheetPath, access: DocumentAccess, count: Int)] = [],
                       session: SessionInfo, dataFolder: String, updates: PageUpdates.Subscription, raster: Bool, social: SocialMeta? = nil) -> Response {
    // Rögzített projektek elöl (a projekt beállítása, mindenkinek; a Log rögzített ticketjeihez hasonlóan), a sorrend
    // egyébként változatlan – a mappakártyák a lapos projektek után, szintén a rögzítettek elöl.
    func pinnedFirst<T>(_ list: [T], _ pinned: (T) -> Bool) -> [T] { list.filter(pinned) + list.filter { !pinned($0) } }
    let items = pinnedFirst(items) { $0.access.projectRule.pinned == true }
    let folders = pinnedFirst(folders) { $0.access.projectRule.pinned == true }
    let folderCards = folders.map { item in
        """
        <a class="project-card panel folder-card" data-scope="project" \(editorMembership(item.access)) \(menuState(item.access.projectRule)) data-manage="\(item.access.manageable)" href="/\(item.path.url)">
          <span class="folder-card-icon" aria-hidden="true">\(uiIcon("folder"))</span>
          <div class="project-summary"><h2>\(escaped(item.path.name))</h2>
          <span class="muted">/\(escaped(item.path.name))</span> · mappa, \(item.count) munkalap<div class="project-badges">\(projectBadges(item.access))</div></div>
        </a>
        """
    }
    let cards = items.map { item in
        let count = item.count
        return """
        <a class="project-card panel layers-\(min(count, 2))" data-scope="project" data-title="\(escaped(item.title))" \(editorMembership(item.access)) \(menuState(item.access.projectRule)) data-manage="\(item.access.manageable)" data-color-light="\(escaped(item.worksheet.resolvedBackground(mode: "light")))" data-color-dark="\(escaped(item.worksheet.resolvedBackground(mode: "dark")))" data-revision="\(item.worksheet.revision)" href="/\(item.path.folderURL)">
          \(item.access.readable ? "<img class=\"project-background\(raster ? " is-raster" : "")\" loading=\"lazy\" alt=\"\" width=\"\(PreviewRaster.width)\" height=\"\(PreviewRaster.height)\" src=\"/api/preview/\(item.path.url)?v=\(item.worksheet.revision)\(raster ? "&amp;format=webp" : "")\">" : "")
          <div class="project-summary"><h2>\(escaped(item.title))</h2>
          <span class="muted">/\(escaped(item.path.parts.joined(separator: "/")))</span> · \(count + 1) munkalap\(credits(item.worksheet, item.access))<div class="project-badges">\(projectBadges(item.access))\(session.user != nil && item.access.readable ? "<span class=\"log-badge\" data-log-badge=\"\(escaped(item.path.parts[0]))\" hidden></span>" : "")</div></div>
        </a>
        """
    }.joined() + folderCards.joined()
    let create = session.user == nil || session.user?.role == .guest ? "" : "<button type=\"button\" class=\"panel sub-preview new-worksheet\">\(uiIcon("plus"))Új projekt</button><button type=\"button\" class=\"panel sub-preview import-package\">\(uiIcon("download"))Projekt importálása (.zip)</button>"
    // Vendég (nincs bejelentkezve, vagy vendég szerepkör): miért nem lát minden projektet, és miért nincs létrehozás.
    let guestNotice = session.user == nil || session.user?.role == .guest
        ? "<p class=\"guest-notice\" role=\"note\">\(uiIcon("butterfly"))<span>Projektek létrehozásához és szerkesztéséhez be kell jelentkezni. Jelenleg csak a szerkesztők által publikusra állított projektek láthatók.</span></p>" : ""
    let openProject = """
        <form class="header-open" method="get" action="/open"><input aria-label="Munkalap útvonala" name="path" placeholder="Munkalap útvonala" required><button class="\(headerButtonClass)" aria-label="Megnyitás">\(uiIcon("folder"))</button></form>
        """
    return htmlPage(title: "Munkalapok", body: """
        \(siteHeader(user: session.user, csrf: session.csrf, actions: buttonLink("/utmutato.html", "Útmutató", symbol: "file", classes: headerButtonClass), centerAction: openProject))
        <main class="shell">
          <script type="module" src="/cards.js"></script>
          <div class="page-heading"><h1>Munkalapok</h1></div>
          \(guestNotice)
          <div class="project-sections" id="worksheet-cards" data-delete="\(session.user?.role == .admin)" data-csrf="\(session.csrf ?? "")">
            <div class="project-list">\(cards.isEmpty ? "<p class=\"muted\">Még nincs munkalap.</p>" : cards)</div>
            \(create.isEmpty ? "" : "<section class=\"project-actions\" aria-label=\"Új projekt\"><div class=\"project-list\">\(create)</div></section>")
          </div>
        </main>
        \(debugBadge(dataFolder: dataFolder))
        """, updates: updates, social: social)
}

/// Debug buildben a nyitóoldal jobb alsó sarkában: jelzés és az adatmappa valós útvonala (szimbolikus linkek
/// feloldva). Release buildben üres, így élesben semmi nem kerül az oldalba.
private func debugBadge(dataFolder: String) -> String {
    #if DEBUG
    let real = URL(fileURLWithPath: dataFolder, isDirectory: true).resolvingSymlinksInPath().path
    return """
        <aside class="debug-badge" aria-label="Debug build">
          <strong>Debug build</strong><span title="Adatmappa">\(escaped(real))</span>
        </aside>
        """
    #else
    return ""
    #endif
}

/// Önálló SVG-export (/export/svg): minden, a saját szerverre mutató hivatkozás a fájlba kerül, hogy letöltve, a szerver
/// nélkül is teljes legyen. Az ikonkészlet (`/icons.svg#név`) használt szimbólumai a defs-be, a hivatkozás `#név`;
/// a többi `src` / `href` (kép, hang, a fájldoboz letöltése, link-előnézet) belső kéréssel, a letöltő felhasználó
/// munkamenetével (ugyanazok a jogok) töltődik le, és data URL lesz belőle (letöltésnél `download` névvel). Elemenként
/// legfeljebb 20 MB, összesen 100 MB; ami ezen túl van vagy nem tölthető le, hivatkozás marad.
private func selfContainedSVG(_ svg: String, req: Request, publicDirectory: String) async -> String {
    var result = svg
    // Ikonok: a használt szimbólumok az icons.svg-ből.
    let iconPattern = try! NSRegularExpression(pattern: #"href="/icons\.svg#([A-Za-z0-9_-]+)""#)
    let names = Set(iconPattern.matches(in: svg, range: NSRange(svg.startIndex..., in: svg)).compactMap { match in
        Range(match.range(at: 1), in: svg).map { String(svg[$0]) }
    })
    if !names.isEmpty, let sprite = try? String(contentsOfFile: publicDirectory + "icons.svg", encoding: .utf8) {
        let symbols = names.sorted().compactMap { name -> String? in
            guard let start = sprite.range(of: "<symbol id=\"\(name)\""),
                  let end = sprite.range(of: "</symbol>", range: start.upperBound..<sprite.endIndex) else { return nil }
            result = result.replacingOccurrences(of: "href=\"/icons.svg#\(name)\"", with: "href=\"#\(name)\"")
            return String(sprite[start.lowerBound..<end.upperBound])
        }
        if let defs = result.range(of: "<defs>") { result.insert(contentsOf: symbols.joined(), at: defs.upperBound) }
    }
    // Saját szerverre mutató címek (egy / jellel kezdődő, nem // protokoll-relatív): belső kéréssel beágyazva.
    let linkPattern = try! NSRegularExpression(pattern: ##"(src|href)="(/[^/"#][^"]*)""##)
    let source = result as NSString
    let matches = linkPattern.matches(in: result, range: NSRange(location: 0, length: source.length))
    let addresses = Set(matches.map { source.substring(with: $0.range(at: 2)) })
    // Címenként egyszer töltődik le; a csere egyetlen menetben történik. (Korábban címenként a teljes szöveg kétszer
    // cserélődött: 24 beágyazott fájlnál és 18 MB-os kimenetnél ez 7 mp volt, 16 képnél 18 mp.)
    var embedded: [String: (data: String, download: String)] = [:]
    var total = 0
    for escapedAddress in addresses.sorted() {
        let address = escapedAddress.replacingOccurrences(of: "&amp;", with: "&")
        var headers = HTTPHeaders()
        for name in ["cookie", "host", "authorization", "user-agent"] { for value in req.headers[name] { headers.add(name: name, value: value) } }
        let inner = Request(application: req.application, method: .GET, url: URI(string: address), headers: headers, remoteAddress: req.remoteAddress, logger: req.logger, on: req.eventLoop)
        // A beágyazás mérethatára a válasz ismert hosszán már a beolvasás előtt érvényesül (CODEX teljesítmény 6): a túl
        // nagy fájl nem kerül a memóriába.
        guard let response = try? await req.application.responder.respond(to: inner).get(), response.status == .ok,
              response.body.count < 0 || (response.body.count <= 20_000_000 && total + response.body.count <= 100_000_000),
              let body = try? await response.body.collect(on: req.eventLoop).get(),
              body.readableBytes <= 20_000_000, total + body.readableBytes <= 100_000_000 else { continue }
        total += body.readableBytes
        let type = (response.headers.first(name: .contentType) ?? "application/octet-stream").split(separator: ";").first.map(String.init) ?? "application/octet-stream"
        let data = "data:" + type.trimmingCharacters(in: .whitespaces) + ";base64," + Data(buffer: body).base64EncodedString()
        // Letöltésnél (Content-Disposition) a fájl neve a `download` attribútumba.
        var download = ""
        if let disposition = response.headers.first(name: "content-disposition") {
            var name: String?
            if let start = disposition.range(of: "filename*=UTF-8''")?.upperBound {
                name = disposition[start...].prefix { $0 != ";" }.removingPercentEncoding
            } else if let start = disposition.range(of: "filename=\"")?.upperBound, let end = disposition[start...].firstIndex(of: "\"") {
                name = String(disposition[start..<end])
            }
            if let name, !name.isEmpty { download = " download=\"" + escaped(name) + "\"" }
        }
        embedded[escapedAddress] = (data, download)
    }
    guard !embedded.isEmpty else { return result }
    // Egy menetben: a találatok közti szöveg változatlanul, a beágyazott címek helyén a data URL (href-nél a letöltési névvel).
    var output = ""
    output.reserveCapacity(source.length + embedded.values.reduce(0) { $0 + $1.data.utf8.count })
    var position = 0
    for match in matches {
        let address = source.substring(with: match.range(at: 2))
        guard let item = embedded[address] else { continue }
        output += source.substring(with: NSRange(location: position, length: match.range.location - position))
        let attribute = source.substring(with: match.range(at: 1))
        output += attribute + "=\"" + item.data + "\"" + (attribute == "href" ? item.download : "")
        position = match.range.location + match.range.length
    }
    output += source.substring(from: position)
    return output
}

private func siteMode(_ req: Request) -> String? {
    let value = req.query[String.self, at: "mode"] ?? req.cookies["tn_display"]?.string
    return value == "light" || value == "dark" ? value : nil
}

/// A lap oldala. Alapból (`live == false`) a vászon helyén a szerver statikus előnézete áll (`/api/preview/<lap>?drawing=1`,
/// `<img>`): nincs jelenlét, lézer, csevegés, buborék, kattintható doboz; az oldalt a `sheet-view.js` frissíti. `live`: a
/// régi megtekintő (a vászon SVG-je az oldalban, `viewer.js`).
private func passivePage(_ req: Request, path: WorksheetPath, worksheet: Worksheet, session: SessionInfo, access: DocumentAccess, children: [(path: WorksheetPath, worksheet: Worksheet, access: DocumentAccess)], files: [URL], texts: [String: String] = [:], live: Bool = false, updates: PageUpdates.Subscription) throws -> Response {
    let previews = children.map { child in
        """
        <a class="sub-preview preview-link" data-scope="sheet" data-main="\(child.path.isMain)" \(child.path.parts.count > path.parts.count ? "data-folder-name=\"\(escaped(child.path.parts.last!))\" data-folder-parent=\"\(path.folderURL)\"" : "") \(menuState(child.access.sheetRule)) data-manage="\(child.access.manageable)" href="/\(child.path.url)">
          <strong><span aria-hidden="true">• </span>\(escaped(child.worksheet.title))</strong>
          <span class="preview-frame">\(child.access.locked ? "<span class=\"locked-preview\">Jelszó szükséges</span>" : "<img loading=\"lazy\" alt=\"\" src=\"/api/preview/\(child.path.url)?v=\(child.worksheet.revision)\">")</span>
          <small>Létrehozó: \(escaped(child.worksheet.creator ?? "ismeretlen"))</small>
        </a>
        """
    }.joined()
    let base = "/" + path.url
    let edit = access.editable
        ? "<a class=\"button small viewer-edit\" href=\"/edit/\(path.url)\" aria-label=\"Szerkesztés\" title=\"Szerkesztés\">\(uiIcon("edit"))Szerkesztés</a>"
        : "<button type=\"button\" class=\"button small viewer-edit\" disabled>\(uiIcon("edit"))Szerkesztés</button>"
    let manageEditors = path.parts.count == 1 && access.invitable
        ? "<button type=\"button\" class=\"button small\" data-manage-editors>Szerkesztők kezelése</button>" : ""
    let downloads = buttonLink("/" + path.url + "?list", "Mappa", symbol: "folder", classes: "button small") + [
        ("svg", "SVG"), ("thnode", "ThinkNodes"), ("text", "Text"),
    ].map { format, title in
        buttonLink("/export/" + format + "/" + path.url, title, symbol: "download", classes: "button small")
    }.joined() + (access.manageable && session.user != nil && session.user?.role != .guest
        ? "<button type=\"button\" class=\"button small\" data-package-export>\(uiIcon("download"))ZIP</button>" : "")
    let note: String
    if let noteID = req.query[String.self, at: "note"] {
        guard let node = worksheet.nodes.first(where: { $0.id == noteID && !$0.isJunction }) else { throw Abort(.notFound) }
        note = """
            <article class="panel passive-note"><a class="muted" href="\(base)">Vissza a munkalaphoz</a>
              <h2>\(escaped(node.name))</h2>
              <div class="formatted-text md-github\(node.justified == true ? " justified-text" : "")">\(node.text.isEmpty ? "<p>Még nincs leírás.</p>" : githubMarkdownHTML(node.text, hardBreaks: true))</div>
            </article>
            """
    } else {
        note = ""
    }
    let host = req.headers.first(name: .host)
    let display = worksheet.painted(mode: siteMode(req))
    let theme = Themes.catalog.first { $0.id == worksheet.appearance?.theme }
    let graphicsJSON = String(decoding: try JSONEncoder().encode(theme?.graphics), as: UTF8.self)
    let selectionSample = Worksheet(appearance: worksheet.appearance, title: "", background: "@\(theme?.graphics?.selection ?? 4)")
    let selectionColor = selectionSample.painted(mode: siteMode(req)).backgroundColor
    let canvas = live ? renderWorksheetCanvas(display, noteBase: base, siteHost: host, linkBase: path.folderURL, fileText: { $0.file.flatMap { texts[$0.textKey] } }) : nil
    let tooltips = (canvas?.tooltipNodes ?? []).map {
        let justification = $0.justified == true ? " data-justified" : ""
        // A doboz szövege formázott markdown (a sima sortörés új sor); a megjegyzés (fájl-, előnézetes és grafikondoboz) sima szöveg.
        let content = $0.hasComment ? "<div class=\"plain-comment\">\(escaped($0.text))</div>" : "<div class=\"md-github\">\(githubMarkdownHTML($0.text, hardBreaks: true))</div>"
        let body = $0.uppercase == true ? "<div class=\"is-uppercase\">\(content)</div>" : content
        return "<template data-tooltip=\"\($0.id)\" data-align=\"\($0.alignment.rawValue)\"\(justification)>\(body)</template>"
    }.joined()
    // A lap leírása GitHub-nézetben (a sima sortörés új sor).
    let introduction = worksheet.text.map { githubMarkdownHTML($0, hardBreaks: true) } ?? ""
    let notes = introduction.isEmpty ? "" :
        "<section class=\"panel worksheet-notes\"><div class=\"formatted-text md-github\(worksheet.textJustified == true ? " justified-text" : "")\">\(introduction)</div></section>"
    let external = worksheet.nodes.compactMap { node -> String? in
        guard let link = node.link?.worksheetLink, link.isExternal(siteHost: host),
              let href = link.destination(from: path) else { return nil }
        return "<li><a href=\"\(escaped(href))\" target=\"_blank\" rel=\"noopener noreferrer\">\(uiIcon("link"))<span>\(escaped(node.name.isEmpty ? href : node.name))</span></a></li>"
    }.joined()
    let attachments = files.map { file in
        let name = file.lastPathComponent
        return "<li><a data-scope=\"attachment\" data-manage=\"\(access.manageable)\" data-document=\"\(path.url)\" data-filename=\"\(escaped(name))\" href=\"/api/attachment/\(path.url)?name=\(encodeQuery(name))\">\(uiIcon("download"))<span>\(escaped(name))</span></a></li>"
    }.joined()
    // Az „Új munkalap” ugyanolyan kártya, mint a további munkalapoké: cím, előnézet helye, alsó sor.
    // Új munkalap: ebbe a mappába; Új mappa: almappa a saját első lapjával.
    let newPage = access.editable ? [("sheet", "Új munkalap", "plus"), ("folder", "Új mappa", "folder")].map { kind, label, icon in
        "<button type=\"button\" class=\"sub-preview preview-link new-worksheet new-sheet-card\" data-kind=\"\(kind)\"><strong><span aria-hidden=\"true\">• </span>\(label)</strong><span class=\"preview-frame new-sheet-preview\">\(uiIcon(icon))</span><small>&#160;</small></button>"
    }.joined() : ""
    let childList = "<div class=\"project-list\" data-current-sheet=\"\(path.folderURL)\">\(previews)\(newPage)</div>"
    let childSection = previews.isEmpty ? (newPage.isEmpty ? "" : "<div class=\"viewer-new-worksheet\">\(childList)</div>")
        : "<section class=\"worksheet-section\"><h2>További munkalapok</h2>\(childList)</section>"
    let attachmentSection = attachments.isEmpty ? "" :
        "<section class=\"worksheet-section\"><h2><a href=\"\(base)?list\">Mappa tartalma</a></h2><ul class=\"worksheet-links\">\(attachments)</ul></section>"
    let linkSection = external.isEmpty ? "" :
        "<section class=\"worksheet-section\"><h2>Külső hivatkozások</h2><ul class=\"worksheet-links\">\(external)</ul></section>"
    // Fel: a szülőmappa (főlapja); a projekt gyökerének lapjainál nincs.
    let parent = path.parts.count > 1
        ? "<a class=\"button small\" aria-label=\"Szülőmappa\" title=\"Szülőmappa\" href=\"/\(path.parts.dropLast().map(WorksheetPath.encodeSegment).joined(separator: "/"))\">\(uiIcon("parent-up"))</a>" : ""
    // Statikus előnézet: mindig a lap rajza (`drawing=1`: a kártyákhoz beállított előnézeti kép helyett is), a revízióval címezve.
    let picture = "<img class=\"passive-canvas passive-preview\" alt=\"\(escaped(worksheet.title))\" src=\"/api/preview/\(path.url)?drawing=1&amp;v=\(worksheet.revision)\(siteMode(req).map { "&amp;mode=" + $0 } ?? "")\">"
    return htmlPage(title: worksheet.title, body: """
        \(siteHeader(path: path.isMain ? path.folderURL : path.url, project: worksheet.title, user: session.user, csrf: session.csrf, canEdit: access.editable, here: "/" + path.folderURL + "?sheet=" + encodeQuery(path.sheet ?? path.name)))
        \(live ? "<script type=\"module\" src=\"/viewer.js?v=38\"></script>" : "<script type=\"module\" src=\"/sheet-view.js?v=1\"></script>")
        <main class="shell" id="worksheet-view" data-graphics="\(escaped(graphicsJSON))" data-selection="\(selectionColor)" data-site-mode="\(siteMode(req) ?? "light")" data-path="\(path.url)" data-csrf="\(token(req))" data-revision="\(worksheet.revision)" data-editable="\(access.editable)" data-member="\(session.user != nil)" data-user="\(escaped(session.user?.name ?? ""))">
          <a hidden data-current-document data-scope="\(path.parts.count == 1 && path.isMain ? "project" : "sheet")" data-main="\(path.isMain)" \(editorMembership(access)) \(menuState(access.sheetRule)) data-manage="\(access.manageable)" href="\(base)">Munkalap</a>
          <div class="viewer-heading">\(parent)<h1><span aria-hidden="true">• </span>\(escaped(worksheet.title))</h1><div class="viewer-heading-credits">\(credits(worksheet, access))</div></div>
          <div class="passive-frame panel">
            <svg class="canvas-background" aria-hidden="true"><rect width="100%" height="100%" fill="\(display.backgroundColor)"/></svg>
            \(canvas?.svg ?? picture)
            <div class="viewer-edit-slot">\(edit)</div>
            <button class="button fullscreen" type="button" aria-label="Teljes képernyő">\(uiIcon("fit"))</button>
            \(live ? "<div class=\"participants\" aria-label=\"Jelenlévők\"></div>" : "")
          </div>
          <div data-viewer-notes>\(tooltips)\(notes)\(note)</div>
          <div class="viewer-meta">
            <div class="viewer-credits">\(manageEditors)</div>
            <nav class="viewer-downloads" aria-label="Letöltések">\(downloads)</nav>
          </div>
          <div data-viewer-sections>
            \(childSection)\(attachmentSection)\(linkSection)
          </div>
        </main>
        """, updates: updates)
}

private func requireAdmin(_ req: Request, store: WorksheetStore) throws -> SessionInfo {
    let identity = try session(req, store: store)
    guard try identity.editor().role == .admin else { throw Abort(.forbidden) }
    return identity
}

private struct AdminUserForm: Content {
    var name: String
    var role: Role?
    var password: String?
    /// A fiókhoz rendelt Google-fiók e-mail-címe; hiányzó mező = változatlan, üres = leválasztás.
    var google: String?
    var csrf: String
}

private func localSetup(_ req: Request) -> Bool {
    guard let host = req.headers.first(name: .host)?.lowercased(),
          let ip = req.remoteAddress?.ipAddress, ip == "127.0.0.1" || ip == "::1" else { return false }
    return ["localhost", "127.0.0.1", "[::1]"].contains { host == $0 || host.hasPrefix($0 + ":") }
}

private func hashPassword(_ input: String?) throws -> String? {
    guard let input, !input.isEmpty else { return nil }
    guard (10...72).contains(input.utf8.count) else {
        throw Abort(.unprocessableEntity, reason: "A jelszó hossza 10–72 bájt lehet.")
    }
    return try Bcrypt.hash(input)
}

private func configureAdmin(_ app: any RoutesBuilder, store: WorksheetStore, live: Collaboration, google: Bool) {
    app.get("admin") { req async throws -> Response in
        let identity = try session(req, store: store)
        let updates = live.pages.subscribe(.admin)
        let users = try store.allUsers()
        if users.isEmpty && !store.testMode {
            let form = localSetup(req) ? """
                <form method="post" action="/admin/setup" class="stack panel">
                  \(csrfInput(token(req)))
                  <label>Felhasználónév<input name="name" autocomplete="username" pattern="[A-Za-z0-9-]+" maxlength="\(userNameLimit)" required></label>
                  <label>Jelszó<input name="password" type="password" autocomplete="new-password" minlength="10" required></label>
                  <button class="button primary" type="submit">\(uiIcon("plus"))Adminisztrátor létrehozása</button>
                </form>
                """ : "<p>Az első adminisztrátort helyi böngészőből vagy a <code>./run.sh user admin admin</code> paranccsal hozhatod létre.</p>"
            return htmlPage(title: "Első beállítás", body: """
                \(siteHeader(user: nil, csrf: nil))
                <main class="shell narrow"><h1>Első beállítás</h1>\(form)</main>
                """)
        }
        guard let user = identity.user, let csrf = identity.csrf else { return redirect("/login?next=/admin") }
        guard user.role == .admin else { throw Abort(.forbidden) }
        let settings = try store.settings()
        let legacy = try await req.application.threadPool.runIfActive { store.legacyNames() }
        return adminPage(users: users, settings: settings, requests: try store.accessRequests(),
                         messages: try store.adminMessages(), deleted: store.deletedProjects(), user: user, csrf: csrf,
                         dataDirectoryPath: store.dataDirectoryPath, google: google, updates: updates,
                         legacyNames: legacy, renamed: req.query[Int.self, at: "renamed"])
    }

    app.post("admin", "setup") { req async throws -> Response in
        guard localSetup(req) else { throw Abort(.forbidden) }
        let form = try req.content.decode(AdminUserForm.self)
        try verify(req, token: form.csrf)
        let user = try await req.application.threadPool.runIfActive {
            guard let hash = try hashPassword(form.password) else { throw Abort(.unprocessableEntity) }
            try store.setUser(name: form.name, role: .admin, passwordHash: hash, initialOnly: true)
            return User(name: form.name, role: .admin, passwordHash: hash)
        }
        try await signIn(req, user: user)
        live.accountChanged()
        return redirect("/admin")
    }

    app.post("admin", "settings") { req -> Response in
        struct Form: Content { var requireLogin: String?; var googleRequests: String?; var googleDomains: String?; var csrf: String }
        _ = try requireAdmin(req, store: store)
        let form = try req.content.decode(Form.self)
        try verify(req, token: form.csrf)
        // A Google-mezők csak bekapcsolt Google-bejelentkezésnél vannak az űrlapon; nélkülük a szabály változatlan.
        let access = try form.googleDomains.map {
            GoogleAccess(requests: form.googleRequests == "on", domains: try GoogleAccess.domains(from: $0))
        }
        try store.setSettings(SiteSettings(requireLogin: form.requireLogin == "on", googleAccess: access))
        live.accountChanged()
        return redirect("/admin")
    }

    // Hozzáférés-kérelmek elbírálása: jóváhagyás, elutasítás, elutasítás feloldása.
    app.post("admin", "requests") { req async throws -> Response in
        struct Form: Content { var email: String; var name: String?; var role: Role?; var action: String; var csrf: String }
        _ = try requireAdmin(req, store: store)
        let form = try req.content.decode(Form.self)
        try verify(req, token: form.csrf)
        try await req.application.threadPool.runIfActive {
            switch form.action {
            case "approve":
                guard let name = form.name, let role = form.role else { throw Abort(.badRequest) }
                try store.approveAccess(email: form.email, name: name, role: role)
            case "reject": try store.rejectAccess(email: form.email)
            case "forget": try store.forgetRejectedAccess(email: form.email)
            default: throw Abort(.badRequest)
            }
        }
        live.accountChanged()
        return redirect("/admin")
    }

    app.post("admin", "avatar") { req -> Response in
        struct Form: Content { var name: String; var avatar: Int; var csrf: String }
        _ = try requireAdmin(req, store: store)
        let form = try req.content.decode(Form.self)
        try verify(req, token: form.csrf)
        try store.assignAvatar(form.avatar, to: form.name)
        live.accountChanged()
        return redirect("/admin")
    }

    /// A felhasználó színe (#rrggbb); üres érték = vissza az automatikus színre.
    app.post("admin", "color") { req -> Response in
        struct Form: Content { var name: String; var color: String; var csrf: String }
        _ = try requireAdmin(req, store: store)
        let form = try req.content.decode(Form.self)
        try verify(req, token: form.csrf)
        try store.assignColor(form.color.isEmpty ? nil : form.color, to: form.name)
        live.accountChanged()
        return redirect("/admin")
    }

    app.post("admin", "users") { req async throws -> Response in
        _ = try requireAdmin(req, store: store)
        let form = try req.content.decode(AdminUserForm.self)
        try verify(req, token: form.csrf)
        guard let role = form.role else { throw Abort(.badRequest) }
        try await req.application.threadPool.runIfActive {
            try store.setUser(name: form.name, role: role, passwordHash: hashPassword(form.password),
                              google: form.google.map { Optional($0) })
        }
        live.accountChanged()
        return redirect("/admin")
    }

    app.post("admin", "users", "delete") { req -> Response in
        let identity = try requireAdmin(req, store: store)
        let form = try req.content.decode(AdminUserForm.self)
        try verify(req, token: form.csrf)
        guard form.name != identity.user?.name else { throw Abort(.forbidden, reason: "A saját fiókodat nem törölheted.") }
        try store.removeUser(named: form.name)
        live.accountChanged()
        return redirect("/admin")
    }

    // Törölt projektek (a gyökér lomtára): visszaállítás, végleges törlés, ürítés.
    app.post("admin", "trash") { req async throws -> Response in
        struct Form: Content { var id: String?; var action: String; var confirm: String?; var csrf: String }
        _ = try requireAdmin(req, store: store)
        let form = try req.content.decode(Form.self)
        try verify(req, token: form.csrf)
        // Végleges törlés csak a „Végleg” jelölőnégyzettel (a gombot a kliens addig tiltja).
        guard form.action == "restore" || form.confirm == "on" else {
            throw Abort(.badRequest, reason: "A végleges törléshez be kell jelölni a „Végleg” négyzetet.")
        }
        let restored = try await req.application.threadPool.runIfActive { () -> WorksheetPath? in
            switch form.action {
            case "restore":
                guard let id = form.id else { throw Abort(.badRequest) }
                return try store.restoreProject(id)
            case "purge":
                guard let id = form.id else { throw Abort(.badRequest) }
                try store.purgeDeletedProjects(id)
            case "empty": try store.purgeDeletedProjects()
            default: throw Abort(.badRequest)
            }
            return nil
        }
        if let restored { live.pages.publish(.structure, at: restored) }
        live.accountChanged()
        return redirect("/admin#deleted-projects")
    }

    // Egyszeri névátállítás (admin): minden projekt, mappa és lap fizikai neve ASCII-ra; a régi név a megjelenített név.
    app.post("admin", "migrate-names") { req async throws -> Response in
        struct Form: Content { var csrf: String; var confirm: String? }
        _ = try requireAdmin(req, store: store)
        let form = try req.content.decode(Form.self)
        try verify(req, token: form.csrf)
        guard form.confirm == "on" else { throw Abort(.badRequest, reason: "Az átállításhoz be kell jelölni a megerősítést.") }
        let changes = try await req.application.threadPool.runIfActive { try live.migrateNames() }
        req.logger.notice("Name migration: \(changes.count) renamed: \(changes.map { $0.from + " → " + $0.to }.joined(separator: ", "))")
        return redirect("/admin?renamed=\(changes.count)#name-migration")
    }

    app.delete("api", "worksheet", "**") { req async throws -> Response in
        _ = try requireAdmin(req, store: store)
        try verify(req, token: req.headers.first(name: "X-CSRF-Token"))
        guard let match = req.headers.first(name: .ifMatch), match.hasPrefix("\""), match.hasSuffix("\""),
              let revision = Int(match.dropFirst().dropLast()) else { throw Abort(.preconditionRequired) }
        let path = try await store.sheetPath(req)
        try await req.application.threadPool.runIfActive { try live.archive(path, expected: revision) }
        return Response(status: .noContent)
    }
}

private func adminPage(users: [User], settings: SiteSettings, requests: (pending: [AccessRequest], rejected: [String]),
                       messages: [AdminMessage], deleted: [WorksheetStore.DeletedProject], user: User, csrf: String,
                       dataDirectoryPath: String, google: Bool, updates: PageUpdates.Subscription, legacyNames: [String] = [], renamed: Int? = nil) -> Response {
    // Google-fiók mező: csak akkor látszik, ha a szerveren be van állítva a Google-bejelentkezés.
    func googleField(_ email: String?) -> String {
        !google ? "" : "<label>Google-fiók<input name=\"google\" type=\"email\" autocomplete=\"off\" maxlength=\"254\" value=\"\(escaped(email ?? ""))\" placeholder=\"nincs hozzárendelve\"></label>"
    }
    let fieldsClass = google ? "account-fields with-google" : "account-fields"
    // Hozzáférés-kérés Google-fiókkal: szabály a Hozzáférés panelen, kérelmek külön panelen.
    let access = settings.googleAccess ?? GoogleAccess()
    let accessFields = !google ? "" : """
        <label class="check"><input type="checkbox" name="googleRequests"\(access.requests ? " checked" : "")>Ismeretlen Google-fiókkal lehet hozzáférést kérni (adminisztrátori jóváhagyással)</label>
        <label>Csak ezekről az e-mail-domainekről (üresen: bármelyikről)<input name="googleDomains" value="\(escaped(access.domains.joined(separator: ", ")))" placeholder="ceg.hu, masik.com" autocomplete="off"></label>
        """
    let day = DateFormatter()
    day.dateFormat = "yyyy-MM-dd"
    let pendingRows = requests.pending.map { request in
        """
        <div class="account-row">
          <form method="post" action="/admin/requests" class="account-fields with-google request-fields">
            \(csrfInput(csrf))<input type="hidden" name="email" value="\(escaped(request.email))">
            <strong>\(escaped(request.email))<br><small class="muted">\(day.string(from: Date(timeIntervalSince1970: request.date)))</small></strong>
            <label>Felhasználónév<input name="name" pattern="[A-Za-z0-9-]+" maxlength="64" value="\(escaped(request.name))" required></label>
            <label>Szerepkör\(roles(.guest))</label>
            <button class="button primary" type="submit" name="action" value="approve">\(uiIcon("plus"))Jóváhagyás</button>
            <button class="button danger" type="submit" name="action" value="reject" formnovalidate>\(uiIcon("trash"))Elutasítás</button>
          </form>
        </div>
        """
    }.joined()
    let rejectedRows = requests.rejected.map { email in
        """
        <form method="post" action="/admin/requests" class="rejected-request">
          \(csrfInput(csrf))<input type="hidden" name="email" value="\(escaped(email))">
          <span>\(escaped(email))</span>
          <button class="button" type="submit" name="action" value="forget">Feloldás</button>
        </form>
        """
    }.joined()
    // Törölt projektek: a gyökér lomtárából visszaállíthatók vagy véglegesen törölhetők (a jelölőnégyzet a megerősítés).
    let deletedRows = deleted.map { project in
        """
        <form method="post" action="/admin/trash" class="rejected-request deleted-project">
          \(csrfInput(csrf))<input type="hidden" name="id" value="\(escaped(project.id))">
          <span><strong>\(escaped(project.name))</strong>\(project.date.map { " <small class=\"muted\">\(day.string(from: $0))</small>" } ?? "")</span>
          <span class="deleted-actions">
            <button class="button" type="submit" name="action" value="restore">\(uiIcon("restore"))Visszaállítás</button>
            <label class="check"><input type="checkbox" name="confirm" data-enables="purge">Végleg</label>
            <button class="button danger" type="submit" name="action" value="purge" data-purge disabled>\(uiIcon("trash"))Törlés</button>
          </span>
        </form>
        """
    }.joined()
    let deletedPanel = deleted.isEmpty ? "" : """
        <section class="panel admin-panel" id="deleted-projects">
          <h2>Törölt projektek <small class="muted">\(deleted.count)</small></h2>
          <p class="muted">A törölt projektek a projektmappa <code>.trash</code> mappájában vannak. A visszaállítás az eredeti néven történik; a végleges törlés nem vonható vissza.</p>
          \(deletedRows)
          <form method="post" action="/admin/trash" class="rejected-request deleted-project">
            \(csrfInput(csrf))
            <span>Minden törölt projekt</span>
            <span class="deleted-actions">
              <label class="check"><input type="checkbox" name="confirm" data-enables="purge">Végleg</label>
              <button class="button danger" type="submit" name="action" value="empty" data-purge disabled>\(uiIcon("trash"))Lomtár ürítése</button>
            </span>
          </form>
        </section>
        """
    // Egyszeri névátállítás: ha van még nem ASCII nevű projekt, mappa vagy lap (vagy most futott le).
    let legacyList = legacyNames.prefix(40).map { "<li><code>\(escaped($0))</code></li>" }.joined()
    let namePanel = legacyNames.isEmpty && renamed == nil ? "" : """
        <section class="panel admin-panel admin-wide" id="name-migration">
          <h2>Mappa- és fájlnevek ASCII-ra</h2>
          \(renamed.map { "<p role=\"status\"><strong>Kész: \($0) név átállítva.</strong></p>" } ?? "")
          \(legacyNames.isEmpty ? "<p class=\"muted\">Minden projekt, mappa és lap neve ASCII.</p>" : """
            <p>\(legacyNames.count) projekt, mappa vagy lap neve ékezetes, nagybetűs vagy szóközös – a címükben százalékos kódolás van. Az átállítás a fizikai nevüket ASCII-ra cseréli (kisbetű, ékezet nélkül, a szóköz <code>_</code>), a régi név a megjelenített név marad; a laplinkek az új címre mutatnak, a régi címek átirányítanak. A nyitott szerkesztők kapcsolata lezárul.</p>
            <ul class="muted">\(legacyList)\(legacyNames.count > 40 ? "<li>… és még \(legacyNames.count - 40)</li>" : "")</ul>
            <form method="post" action="/admin/migrate-names" class="rejected-request">
              \(csrfInput(csrf))
              <label class="check"><input type="checkbox" name="confirm" data-enables="purge">Megerősítem</label>
              <button class="button primary" type="submit" data-purge disabled>Átállítás</button>
            </form>
            """)
        </section>
        """
    // Adminisztrátori jelzések (AdminMessage): a fejléc jelvénye ide vezet.
    let messagePanel = messages.isEmpty ? "" : """
        <section class="panel admin-panel admin-messages admin-wide" id="admin-messages">
          <h2>Teendők</h2>
          <ul>\(messages.map { "<li data-kind=\"\($0.kind.rawValue)\"><a href=\"\(escaped($0.link))\">\(escaped($0.text))</a></li>" }.joined())</ul>
        </section>
        """
    let requestPanel = requests.pending.isEmpty && requests.rejected.isEmpty && !(google && access.requests) ? "" : """
        <section class="panel admin-panel admin-wide" id="access-requests">
          <h2>Hozzáférési kérelmek\(requests.pending.isEmpty ? "" : " (\(requests.pending.count))")</h2>
          \(requests.pending.isEmpty ? "<p class=\"muted\">Nincs függő kérelem.</p>" : "<p class=\"muted\">Meglévő, Google-fiók nélküli felhasználó nevét megadva a cím hozzá kapcsolódik, a szerepköre nem változik.</p>" + pendingRows)
          \(requests.rejected.isEmpty ? "" : "<details class=\"new-account\"><summary>Elutasított címek (\(requests.rejected.count))</summary>\(rejectedRows)</details>")
        </section>
        """
    func roles(_ current: Role) -> String {
        """
        <select name="role"><option value="editor"\(current == .editor ? " selected" : "")>Szerkesztő</option>
        <option value="admin"\(current == .admin ? " selected" : "")>Adminisztrátor</option>
        <option value="guest"\(current == .guest ? " selected" : "")>Vendég</option></select>
        """
    }
    let accountRows = users.map { account in
        let currentAvatar = settings.preferences?[account.name]?.avatar ?? 1
        let explicitColor = settings.preferences?[account.name]?.color
        let currentColor = settings.color(for: account.name)
        let avatarIcon = avatarSymbol(currentAvatar, color: currentColor)
        let dialogID = "avatar-" + escaped(account.name)
        // A Törlés helye minden sorban megvan (a saját fióknál letiltott gomb), így a sorok egy rácsba esnek.
        let delete = user.name == account.name
            ? "<div class=\"account-delete\"><button class=\"button danger\" type=\"button\" disabled title=\"A saját fiókodat nem törölheted\">\(uiIcon("trash"))Törlés</button></div>"
            : """
            <form method="post" action="/admin/users/delete" class="account-delete">
              \(csrfInput(csrf))<input type="hidden" name="name" value="\(escaped(account.name))">
              <button class="button danger" type="submit" aria-label="Törlés · \(escaped(account.name))">\(uiIcon("trash"))Törlés</button>
            </form>
            """
        return """
            <div class="account-row user-row">
              <button type="button" class="button current-avatar" data-avatar-dialog="\(dialogID)" aria-haspopup="dialog" aria-label="Avatar kiválasztása · \(escaped(account.name))">\(avatarIcon)</button>
              <dialog id="\(dialogID)" class="panel avatar-dialog" aria-labelledby="\(dialogID)-title">
                <h3 id="\(dialogID)-title">Avatar és szín · \(escaped(account.name))</h3>
                \(appearanceForms(name: account.name, avatar: currentAvatar, color: currentColor, explicitColor: explicitColor, csrf: csrf, base: "/admin"))
                <form method="dialog"><button class="button">Bezárás</button></form>
              </dialog>
              <form method="post" action="/admin/users" class="\(fieldsClass) user-fields">
                \(csrfInput(csrf))<input type="hidden" name="name" value="\(escaped(account.name))">
                <strong>\(escaped(account.name))\(user.name == account.name ? " <small class=\"muted\">(te)</small>" : "")</strong>
                <label>Szerepkör\(roles(account.role))</label>
                <label>Új jelszó<input name="password" type="password" autocomplete="new-password" minlength="10" placeholder="Változatlan"></label>
                \(googleField(account.google))
                <button class="button" type="submit">\(uiIcon("save"))Mentés</button>
              </form>
              \(delete)
            </div>
            """
    }.joined()
    return htmlPage(title: "Beállítások", body: """
        \(siteHeader(user: user, csrf: csrf, showAdminLogout: true))
        <script type="module" src="/admin-avatars.js?v=2"></script>
        <script type="module" src="/inplace-forms.js?v=1"></script>
        <main class="shell admin-shell" data-inplace=".admin-shell, .site-header .header-actions">
          <h1>Beállítások</h1>
          <div class="admin-columns">
          \(messagePanel)
          <section class="panel admin-panel">
            <h2>Hozzáférés</h2>
            <form method="post" action="/admin/settings" class="stack">
              \(csrfInput(csrf))
              <label class="check"><input type="checkbox" name="requireLogin"\(settings.requireLogin ? " checked" : "")>Megtekintéshez is szükséges bejelentkezni</label>
              \(accessFields)
              <button class="button primary" type="submit">\(uiIcon("save"))Beállítások mentése</button>
            </form>
          </section>
          <section class="panel admin-panel">
            <h2>Projektmappa</h2>
            <p>Az aktív projektadatok teljes elérési útja:</p>
            <code class="admin-path">\(escaped(dataDirectoryPath))</code>
          </section>
          \(requestPanel)
          \(namePanel)
          \(deletedPanel)
          <section class="panel admin-panel admin-users\(deleted.isEmpty ? " admin-wide" : "")" id="users">
            <h2>Felhasználók <small class="muted">\(users.count)</small></h2>
            \(accountRows)
            <details class="new-account">
              <summary class="button">\(uiIcon("plus"))Új felhasználó</summary>
              <form method="post" action="/admin/users" class="\(fieldsClass) user-fields">
                \(csrfInput(csrf))
                <label>Név<input name="name" pattern="[A-Za-z0-9-]+" maxlength="\(userNameLimit)" title="Ékezet nélküli betű, szám, kötőjel; legfeljebb \(userNameLimit) karakter" required></label>
                <label>Szerepkör\(roles(.editor))</label>
                <label>Jelszó<input name="password" type="password" autocomplete="new-password" minlength="10"\(google ? " placeholder=\"Google-fiókkal elhagyható\"" : " required")></label>
                \(googleField(nil))
                <button class="button primary" type="submit">\(uiIcon("plus"))Létrehozás</button>
              </form>
            </details>
          </section>
          </div>
        </main>
        """, updates: updates)
}

/// Avatar- és színválasztó űrlapok (az admin felhasználólistájának párbeszédablaka és a Fiókom oldal közös része).
/// `base`: `/admin` (a `name` mezővel jelölt felhasználónak) vagy `/account` (a bejelentkezett felhasználónak, név nélkül).
private func appearanceForms(name: String, avatar: Int, color: String, explicitColor: String?, csrf: String, base: String) -> String {
    let target = base == "/admin" ? "<input type=\"hidden\" name=\"name\" value=\"\(escaped(name))\">" : ""
    let avatars = (1...avatarCount).map { number in
        "<button name='avatar' value='\(number)' aria-label='Avatar \(number)' aria-pressed='\(avatar == number)'>\(avatarSymbol(number, color: color))</button>"
    }.joined()
    let swatches = userPalette.map { swatch in
        "<button name='color' value='\(swatch)' aria-label='Szín \(swatch)' aria-pressed='\(explicitColor == swatch)'><svg viewBox='0 0 1 1' aria-hidden='true'><rect width='1' height='1' rx='.2' fill='\(swatch)'/></svg></button>"
    }.joined()
    return """
        <form class="avatar-picker" method="post" action="\(base)/avatar">\(csrfInput(csrf))\(target)\(avatars)</form>
        <h4>Szín\(explicitColor == nil ? " (automatikus)" : "")</h4>
        <form class="color-picker" method="post" action="\(base)/color">\(csrfInput(csrf))\(target)\(swatches)</form>
        <form class="color-custom" method="post" action="\(base)/color">\(csrfInput(csrf))\(target)
          <label>Egyedi szín<input type="color" name="color" value="\(color)"></label>
          <button class="button" type="submit">Beállítás</button>
        </form>
        <form class="color-custom" method="post" action="\(base)/color">\(csrfInput(csrf))\(target)<input type="hidden" name="color" value="">
          <button class="button" type="submit"\(explicitColor == nil ? " disabled" : "")>Automatikus szín</button>
        </form>
        """
}

/// Fiókom (`/account`): a bejelentkezett felhasználó maga állítja az avatarját, a színét és a jelszavát. A szerepkört, a
/// nevet és a Google-fiókot továbbra is az admin kezeli. Szkript nélkül is működik (sima űrlapok, átirányítás).
private func configureAccount(_ app: any RoutesBuilder, store: WorksheetStore, live: Collaboration, passwordAttempts: PasswordAttempts) {
    /// A bejelentkezett, tárolt fiókkal rendelkező felhasználó (a tesztmód névtelen „Tester” látogatójának nincs fiókja).
    @Sendable func member(_ req: Request) throws -> (SessionInfo, User, String) {
        let identity = try session(req, store: store)
        guard let user = identity.user, let csrf = identity.csrf else { throw Abort(.unauthorized) }
        return (identity, user, csrf)
    }

    app.get("account") { req async throws -> Response in
        let identity = try session(req, store: store)
        guard let user = identity.user, let csrf = identity.csrf else { return redirect("/login?next=/account") }
        let stored = try await req.application.threadPool.runIfActive { try store.user(named: user.name) != nil }
        let settings = try store.settings()
        return accountPage(user: user, stored: stored, settings: settings, csrf: csrf, notice: req.query[String.self, at: "saved"])
    }

    app.post("account", "avatar") { req -> Response in
        struct Form: Content { var avatar: Int; var csrf: String }
        let (_, user, _) = try member(req)
        let form = try req.content.decode(Form.self)
        try verify(req, token: form.csrf)
        try store.assignAvatar(form.avatar, to: user.name)
        live.accountChanged()
        return redirect("/account?saved=avatar")
    }

    app.post("account", "color") { req -> Response in
        struct Form: Content { var color: String; var csrf: String }
        let (_, user, _) = try member(req)
        let form = try req.content.decode(Form.self)
        try verify(req, token: form.csrf)
        try store.assignColor(form.color.isEmpty ? nil : form.color, to: user.name)
        live.accountChanged()
        return redirect("/account?saved=color")
    }

    app.post("account", "password") { req async throws -> Response in
        struct Form: Content { var current: String?; var password: String; var confirm: String; var csrf: String }
        let (_, user, csrf) = try member(req)
        let form = try req.content.decode(Form.self)
        try verify(req, token: form.csrf)
        func failure(_ status: HTTPResponseStatus, _ message: String) throws -> Response {
            let page = accountPage(user: user, stored: true, settings: try store.settings(), csrf: csrf, problem: message)
            page.status = status
            return page
        }
        guard form.password == form.confirm else { return try failure(.unprocessableEntity, "Az új jelszó és a megismétlése nem egyezik.") }
        let attemptKey = "account:" + user.name.lowercased()
        guard passwordAttempts.allowed(req, target: attemptKey) else { return try failure(.tooManyRequests, PasswordAttempts.message) }
        do {
            let updated = try await req.application.threadPool.runIfActive { () throws -> User in
                guard let hash = try hashPassword(form.password) else {
                    throw Abort(.unprocessableEntity, reason: "Az új jelszó nem lehet üres.")
                }
                return try store.changeOwnPassword(name: user.name, current: form.current, newHash: hash)
            }
            // A saját munkamenet az új jelszóval él tovább; a többi (régi jelszóval indult) munkamenet kilép.
            try await signIn(req, user: updated, google: req.session.data["google"])
            live.accountChanged()
            return redirect("/account?saved=password")
        } catch let error as any AbortError where error.status == .forbidden {
            passwordAttempts.failed(req, target: attemptKey)
            return try failure(.forbidden, error.reason)
        } catch let error as any AbortError where error.status != .internalServerError {
            return try failure(error.status, error.reason)
        }
    }
}

private func accountPage(user: User, stored: Bool, settings: SiteSettings, csrf: String, notice: String? = nil, problem: String? = nil) -> Response {
    let explicitColor = settings.preferences?[user.name]?.color
    let color = settings.color(for: user.name)
    let avatar = settings.preferences?[user.name]?.avatar ?? 1
    let notices = ["avatar": "Az avatar elmentve.", "color": "A szín elmentve.", "password": "Az új jelszó elmentve; a többi eszközön újra be kell jelentkezni."]
    let message = problem.map { "<p class=\"error\" role=\"alert\">\(escaped($0))</p>" }
        ?? notice.flatMap { notices[$0] }.map { "<p class=\"account-notice\" role=\"status\">\(escaped($0))</p>" } ?? ""
    let roles: [Role: String] = [.admin: "adminisztrátor", .editor: "szerkesztő", .guest: "vendég"]
    let body: String
    if stored {
        // A Google-fiókhoz kötött fióknak lehet, hogy nincs ismert jelszava (véletlen értékkel jött létre): ott a jelenlegi
        // jelszó elhagyható (Model.swift changeOwnPassword).
        let currentField = user.google == nil
            ? "<label>Jelenlegi jelszó<input name=\"current\" type=\"password\" autocomplete=\"current-password\" required></label>"
            : "<label>Jelenlegi jelszó <small class=\"muted\">(ha van; Google-fiókkal elhagyható)</small><input name=\"current\" type=\"password\" autocomplete=\"current-password\"></label>"
        body = """
            <section class="panel account-panel">
              <h2>Avatar és szín</h2>
              <p class="account-preview">\(avatarSymbol(avatar, color: color))<strong>\(escaped(user.name))</strong></p>
              \(appearanceForms(name: user.name, avatar: avatar, color: color, explicitColor: explicitColor, csrf: csrf, base: "/account"))
            </section>
            <section class="panel account-panel">
              <h2>Jelszó</h2>
              <form method="post" action="/account/password" class="stack">
                \(csrfInput(csrf))
                <input type="text" name="username" autocomplete="username" value="\(escaped(user.name))" hidden>
                \(currentField)
                <label>Új jelszó<input name="password" type="password" autocomplete="new-password" minlength="10" maxlength="72" required></label>
                <label>Új jelszó még egyszer<input name="confirm" type="password" autocomplete="new-password" minlength="10" maxlength="72" required></label>
                <p class="muted account-hint">10–72 karakter. A csere után a többi eszközön újra be kell jelentkezni.</p>
                <button class="button primary" type="submit">\(uiIcon("save"))Jelszó mentése</button>
              </form>
            </section>
            """
    } else {
        body = "<p class=\"muted panel\">Ehhez a belépéshez (tesztmód) nem tartozik tárolt fiók, így nincs mit beállítani.</p>"
    }
    return htmlPage(title: "Fiókom", body: """
        \(siteHeader(user: user, csrf: csrf))
        <script type="module" src="/inplace-forms.js?v=1"></script>
        <main class="shell narrow account-page" data-inplace=".account-page, .site-header .account">
          <h1>Fiókom</h1>
          <p class="muted">Felhasználónév: <strong>\(escaped(user.name))</strong> · \(roles[user.role] ?? user.role.rawValue)\(user.google.map { " · Google-fiók: " + escaped($0) } ?? "")</p>
          \(message)
          \(body)
        </main>
        """)
}

private struct LinkPreviewShutdown: LifecycleHandler {
    let previews: LinkPreviews
    func shutdownAsync(_ application: Application) async { await previews.shutdown() }
}

/// Kulcsonkénti zár (pl. laponként egy szövegfájl-mentés). A zárak a kulcsok számával nőnek (laponként egy).
final class KeyedLocks: @unchecked Sendable {
    private let lock = NSLock()
    private var locks: [String: NSLock] = [:]

    func withLock<T>(_ key: String, _ body: () throws -> T) rethrows -> T {
        let keyLock = lock.withLock { () -> NSLock in
            if let existing = locks[key] { return existing }
            let created = NSLock()
            locks[key] = created
            return created
        }
        return try keyLock.withLock(body)
    }
}

/// A fájl eleje szövegként: legfeljebb `characters` karakternyi (UTF-8-ban legfeljebb 4 bájt / karakter) bájt olvasódik
/// be, a végén a félbevágott karakter levágva. Nil, ha az eleje nem érvényes UTF-8.
func utf8Prefix(of file: URL, characters: Int) -> String? {
    guard let handle = try? FileHandle(forReadingFrom: file) else { return nil }
    defer { try? handle.close() }
    guard let data = try? handle.read(upToCount: characters * 4) ?? Data() else { return nil }
    let complete = data.count < characters * 4
    for trim in 0...(complete ? 0 : 3) where data.count >= trim {
        if let text = String(data: data.prefix(data.count - trim), encoding: .utf8) { return text }
    }
    return nil
}

/// Leálláskor (`Application.asyncShutdown`, a HTTP-szerver leállítása előtt): a várakozó hosszú lekérdezések
/// azonnal válaszolnak, a WebSocketek bezárulnak – különben a leállás a 10 mp-es türelmi időt kivárva hibával zárul
/// („Server stop took too long”).
struct LiveShutdown: LifecycleHandler {
    let live: Collaboration
    let track: TrackLive

    func shutdownAsync(_ application: Application) async {
        live.shutdown()
        track.dropConnections()
    }
}
