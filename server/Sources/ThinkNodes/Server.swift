import Foundation
import ThinkCore
import ThinkMcp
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
        let publicDirectory = ServerFolder.publicDirectory()
        RenderResources.publicDirectory = publicDirectory
        let dataFolder = URL(fileURLWithPath: options.project, isDirectory: true)
        warnIfNewDataFolder(dataFolder)
        let store = try WorksheetStore(root: dataFolder, testMode: options.test)
        if case let .user(name, role) = options.command {
            try addUser(name: name, role: role, store: store)
            return
        }
        if case let .photo(name, file) = options.command {
            let data = try Data(contentsOf: URL(fileURLWithPath: file, relativeTo: URL(fileURLWithPath: FileManager.default.currentDirectoryPath)))
            try store.setLocalPhoto(data, for: name)
            print("Avatar photo of \(name) stored; restart the running server to see it.")
            return
        }
        // A lapok előmelegítése a háttérben (WorksheetStore.warmSheets): az indulás nem vár rá.
        Thread.detachNewThread { store.warmSheets() }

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
            app.directory.publicDirectory = publicDirectory
            BuildStamp.current = BuildStamp.compute(publicDirectory: publicDirectory)
            if publicDirectory != app.directory.workingDirectory + "Public/" { print("Web files: \(publicDirectory)") }
            app.http.server.configuration.tlsConfiguration = tls
            // A szerveres renderelő (ServerRaster.swift) ezen a címen éri el a saját szervert (és csak ezt).
            let rasterHost = ["", "::", "0.0.0.0", "localhost", "*"].contains(options.effectiveHost) ? "127.0.0.1"
                : options.effectiveHost.contains(":") ? "[" + options.effectiveHost + "]" : options.effectiveHost
            ServerRaster.shared.origin = (options.http ? "http" : "https", rasterHost, port)
            // Tömörített válaszok a szöveges típusokra (HTML, JS, CSS, JSON, SVG): a szerkesztő első betöltése
            // tömörítés nélkül kb. 1 MB; a képek és más, eleve tömörített fájlok változatlanul mennek.
            app.http.server.configuration.responseCompression = .enabledForCompressibleTypes
            store.cleanPackageStaging(all: true)
            store.removeStaleFolderUploads()
            // Mely projektek oldalai várnak engedélyre (WebScripts, az Admin listája); a háttérben fut.
            Thread.detachNewThread { store.webScripts.scanAll() }
            configure(app, store: store, secureCookies: options.secureCookies ? true : nil, motionRate: options.rate, google: google,
                      passwordAttempts: PasswordAttempts(trustProxy: options.trustProxy))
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
}

private struct MarkdownPageResponse: Content {
    var html: String
    var toc: [MarkdownHeading]
}
/// A .md külön ablakában megnyitható fájl legnagyobb mérete (`?md=`, `/api/text/page`).
private let markdownWindowLimit = 4 << 20

struct SessionInfo: Sendable {
    var user: User?
    var csrf: String?
    var unlocks: Set<String> = []
    /// A kérés `Host` fejléce: átnevezéskor az erre a szerverre mutató webcímek (`https://<host>/projekt/…`) is követik.
    var host: String?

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
        tester.adminMessages = try store.adminMessages(for: name).reduce(0) { $0 + $1.count }
        return tester
    }
    guard let name = data["user"], var user = try store.user(named: name),
          data["credential"] == user.passwordHash else { return nil }
    // Google-lal indult munkamenet: csak addig él, amíg ugyanaz a Google-fiók tartozik a felhasználóhoz.
    if let google = data["google"], google != user.google { return nil }
    // Adminnak: a fejléc jelvénye (hány jelzés vár).
    if user.role == .admin { user.adminMessages = try store.adminMessages(for: user.name).reduce(0) { $0 + $1.count } }
    return user
}

private func documentUnlocks(_ data: SessionData) -> Set<String> {
    Set((data["document-unlocks"] ?? "").split(separator: "\n").map(String.init))
}

func session(_ req: Request, store: WorksheetStore) throws -> SessionInfo {
    var info = try sessionInfo(req, store: store)
    info.host = req.headers.first(name: .host)
    return info
}

private func sessionInfo(_ req: Request, store: WorksheetStore) throws -> SessionInfo {
    // Tesztmódban a `tn-test-guest=1` süti vendéggé (belépés nélkülivé) teszi a böngészőt: a vendég nézete (pl. előadás
    // követése bejelentkezett előadóval, Tests/Perf/chrome-guest-present.mjs) így jelszó nélkül kipróbálható.
    if store.testMode && req.cookies["tn-test-guest"]?.string == "1" {
        return SessionInfo(user: nil, csrf: nil, unlocks: req.hasSession ? documentUnlocks(req.session.data) : [])
    }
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

/// A `page` értéke kódolva (a mappához viszonyított út: `almappa/lap`; a perjel marad).
private func encodePage(_ value: String) -> String {
    value.split(separator: "/").map { WorksheetPath.encodeSegment(String($0)) }.joined(separator: "/")
}

/// A mappa oldaltérképe: `/mappa/?map`, a kijelölt lappal (`&page=…`). `folderURL`: kódolt mappaút (`WorksheetPath.folderURL`).
private func mapAddress(_ folderURL: String, page: String? = nil) -> String {
    "/" + folderURL + "/?map" + (page.flatMap { $0.isEmpty ? nil : "&page=" + encodePage($0) } ?? "")
}

/// Végleges átirányítás: csak a cím alakjának javítására (a mappa és a `.web` címe perjellel végződik).
private func permanentRedirect(_ destination: String) -> Response {
    Response(status: .movedPermanently, headers: ["Location": destination])
}

/// A query kulcsai (érték nélküli jelzők is): `?map&page=x` → `["map", "page"]`.
private func queryKeys(_ req: Request) -> Set<String> {
    Set((req.url.query ?? "").split(separator: "&").map { item in
        let key = String(item.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)[0])
        return key.removingPercentEncoding ?? key
    })
}

/// A kérés query-je `?`-lel (vagy üresen) a `removing` kulcsok nélkül, a végén az `adding` párokkal (érték kódolva;
/// nil érték: jelző). A többi elem sorrendje és kódolása változatlan.
private func query(_ req: Request, removing keys: Set<String>, adding: [(String, String?)] = []) -> String {
    var items = (req.url.query ?? "").split(separator: "&").map(String.init).filter { item in
        let key = String(item.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)[0])
        return !keys.contains(key.removingPercentEncoding ?? key)
    }
    items += adding.map { pair in pair.1.map { pair.0 + "=" + $0 } ?? pair.0 }
    return items.isEmpty ? "" : "?" + items.joined(separator: "&")
}

private func worksheetPath(_ raw: String) throws -> WorksheetPath {
    let value = raw.hasPrefix("/") ? raw.dropFirst() : raw[...]
    let parts = value.split(separator: "/", omittingEmptySubsequences: false).map {
        String($0).removingPercentEncoding ?? String($0)
    }
    return try WorksheetPath(parts)
}

/// Belépés utáni cél: a saját oldalak egyike (főoldal, admin, fiók, `.web` oldal, mappa vagy fájl címe a query-jével),
/// más nem (nyitott átirányítás ellen).
private func safeNext(_ value: String?) -> String {
    guard let value, value.hasPrefix("/"), !value.hasPrefix("//"),
          !value.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) || $0 == " " || $0 == "\\" }) else { return "/" }
    if ["/admin", "/account"].contains(value) { return value }
    if let presentation = (try? WebPresentationRequest.candidates(value))?.first { return presentation.url }
    let pieces = value.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)
    let address = String(pieces[0]), query = pieces.count > 1 ? "?" + pieces[1] : ""
    guard address.count > 1, let path = try? worksheetPath(address.hasSuffix("/") ? String(address.dropLast()) : address) else { return "/" }
    return "/" + path.url + (address.hasSuffix("/") ? "/" : "") + query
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

/// Google-belépés vagy -összekötés után: a profilkép címének rögzítése, és ha kell, a kép letöltése a háttérben
/// (UserPhotos.swift). A belépést nem késlelteti; ha a letöltés nem sikerül, a régi állapot marad.
private func googlePhotoAfterSignIn(_ req: Request, name: String, picture: String?, google: GoogleSignIn,
                                    store: WorksheetStore, live: Collaboration) {
    guard let download = try? store.recordGooglePicture(name: name, picture: picture) else { return }
    let client = req.application.client, logger = req.logger
    Task.detached {
        await downloadGooglePhoto(download, google: google, client: client, store: store, live: live, logger: logger)
    }
}

/// A profilkép letöltése és mentése; siker esetén a fiókot mutató oldalak és az élő résztvevők frissülnek.
@discardableResult
private func downloadGooglePhoto(_ download: PhotoDownload, google: GoogleSignIn, client: any Client, store: WorksheetStore,
                                 live: Collaboration, logger: Logger) async -> Bool {
    do {
        let data = try await google.fetchPicture(client, GoogleSignIn.photoAddress(download.picture))
        guard try store.storePhoto(data, for: download) else { return true }
        live.accountChanged()
        return true
    } catch {
        logger.warning("Google profile picture of \(download.name) not stored: \((error as? any AbortError)?.reason ?? String(describing: error))")
        return false
    }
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

func configure(_ application: Application, store: WorksheetStore, secureCookies: Bool? = nil, motionRate rate: Int = 100,
               google: GoogleSignIn? = nil, passwordAttempts: PasswordAttempts = PasswordAttempts()) {
    let live = Collaboration(store: store)
    // Lomtárba tett közös elem visszakerült: a többi lapon akkor törölt / üres dobozzá alakított dobozok visszaállnak
    // (döntés: 2026-12-07). Külön szálon: a hívó (mentés, visszaállítás) ne várjon rá, és ne fusson zárak alatt.
    store.releasedRestored = { [weak live] sheets, user, unlocks in
        // A belső lezárás is gyengén, saját példányként fogja meg (Swift 6: a külső gyenge `var` nem érhető el
        // párhuzamosan futó kódból).
        DispatchQueue.global(qos: .userInitiated).async { [weak live] in
            guard let live else { return }
            for record in sheets {
                guard let sheet = try? store.sheetPath(url: record.sheet) else { continue }
                // Ütközés (közben mentett lap) esetén még egyszer, friss állapotból.
                for _ in 0..<3 {
                    guard var board = try? store.load(sheet, user: user, unlocks: unlocks),
                          WorksheetStore.restoreReleased(record, into: &board) else { break }
                    if (try? live.update(sheet, sheet: board, user: user, client: nil, unlocks: unlocks)) != nil { break }
                }
            }
        }
    }
    // A lap bélyegképe csak akkor készül újra, ha a lapon már senki nincs bent (a szoba kiürülésekor azonnal).
    store.sheetOccupied = { [weak live] key in live?.occupied(key) ?? false }
    // Az időzítve elkészült bélyegkép után a lapot mutató oldalak (főoldal, oldaltérkép) újra lekérik a kártyákat.
    let pages = live.pages
    // Sok egyszerre elkészülő kép (pl. a főoldal első betöltése) egy frissítésbe vonva: 0,5 mp-en belül (a lap elhagyása után
    // a kártya ennyivel hamarabb vált; a további ritkítást a kliens végzi, page-updates.js).
    let madeThumbs = Locked<(paths: [String: WorksheetPath], scheduled: Bool)>(([:], false))
    store.thumbnailMade = { path in
        let schedule = madeThumbs.withLock { state -> Bool in
            state.paths[path.url] = path
            defer { state.scheduled = true }
            return !state.scheduled
        }
        guard schedule else { return }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 0.5) {
            let paths = madeThumbs.withLock { state -> [WorksheetPath] in
                defer { state = ([:], false) }
                return Array(state.paths.values)
            }
            for path in paths { pages.publish(.content, at: path) }
        }
    }
    // Automatikus szerveres kép (docs/szerver-raszter-plan.md, 5. döntés): a lap rajzában kép nélküli .web doboz – ha a
    // projektben engedélyezett, a szerver a háttérben elkészíti a pillanatképet (a mentett aloldalról és görgetésről), a
    // projekt tulajdonosának jogával, és a dobozra írja; dobozonként 10 percenként legfeljebb egyszer próbálja.
    let autoRasterTried = Locked<[String: Date]>([:])
    store.applyRasterLimits()
    store.missingWebPictures = { [weak live] path, project, ids in
        let state = store.serverRaster(project: project)
        guard state.site, state.project, ServerRaster.shared.available, ServerRaster.shared.origin != nil,
              let ownerName = store.projectOwner(project), let owner = try? store.allUsers().first(where: { $0.name == ownerName }) else { return }
        let fresh = autoRasterTried.withLock { tried -> [String] in
            let now = Date()
            tried = tried.filter { now.timeIntervalSince($0.value) < 600 }
            let list = ids.filter { tried[path.url + "#" + $0] == nil }
            for id in list { tried[path.url + "#" + id] = now }
            return list
        }
        guard !fresh.isEmpty else { return }
        Task.detached { await autoWebPictures(path, project: project, ids: Array(fresh.prefix(8)), owner: owner, store: store, live: live) }
    }
    let textFileSaves = KeyedLocks()
    let assets = application.directory.publicDirectory
    store.publicDirectory.withLock { $0 = assets }
    let themeJSON = String(decoding: (try? JSONEncoder().encode(Themes.catalog)) ?? Data(), as: UTF8.self)
    let motionRate = (1...999_999_999).contains(rate) ? rate : 100
    let secure = secureCookies ?? (application.http.server.configuration.tlsConfiguration != nil)
    // Without HTTPS the browser drops the SameSite=None asset cookie, so the lease URL alone grants access.
    // A bérletek fájlban (újraindítás után is élnek) – docs/web-kepek-plan.md.
    let webSessions = WebPresentationSessions(requireCookie: secure, file: store.dataRoot.appendingPathComponent(".web-leases.json"))
    // Tartós munkamenetek (FileSessions): újraindítás után sem lép ki senki, a token sem változik (nincs lapújratöltés).
    let sessionStore = FileSessions(directory: store.dataRoot)
    application.sessions.use { _ in sessionStore }
    // Leálláskor (a többi leállító lépés után) a munkamenetek azonnal kiíródnak; különben az utolsó másodperc
    // be- és kijelentkezése elveszhetne (a fájl összevonva, 1 mp késéssel íródik).
    application.lifecycle.use(SessionsShutdown(sessions: sessionStore))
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
    application.middleware.use(FrameGuardMiddleware())
    application.middleware.use(InvalidAddressMiddleware())
    let compression = StaticCompression()
    application.middleware.use(ThinkNodesPublicFiles(directory: assets, compression: compression))
    if application.environment != .testing { DispatchQueue.global(qos: .utility).async { compression.warm(assets.hasSuffix("/") ? assets : assets + "/") } }
    let app = application.grouped(application.sessions.middleware, ActivityMiddleware(live: live))
    application.routes.defaultMaxBodySize = "16mb"

    app.get("health") { _ in "ok" }
    // Napló (ThinkTrack): oldal, API és élő értesítés (TrackRoutes.swift).
    let track = TrackLive(store: store)
    track.pages = live.pages
    // Leálláskor a hosszú lekérdezések és az élő kapcsolatok elengednek, mielőtt a HTTP-szerver leáll (a Vapor az
    // életciklus-kezelőket a szerver leállítása előtt hívja).
    application.lifecycle.use(LiveShutdown(live: live, track: track))
    track.register(app)

    // A projekt letölthető fájljai külön oldalon (`/<projekt>/?file`, almappa címén is a projekté).
    @Sendable func filesResponse(_ req: Request, project: String, identity: SessionInfo) async throws -> Response {
        let root = try WorksheetPath([project])
        let back = TrackLive.returnAddress(req.query[String.self, at: "from"], project: project)
        let updates = live.pages.subscribe(.index)
        do {
            let (tree, linked, labels) = try await req.application.threadPool.runIfActive { () throws -> (FolderTree, Set<String>, [String]) in
                let tree = try store.folderTree(root, user: identity.user, unlocks: identity.unlocks)
                return (tree, store.linkedFiles(project: project), store.folderTitles([project]))
            }
            return filesPage(project: project, title: tree.listing.title ?? project, tree: tree, linked: linked, session: identity, back: back, labels: labels)
        } catch let error as any AbortError where error.status == .unauthorized {
            return redirect("/login?next=" + encodeQuery(root.filesAddress))
        } catch let error as any AbortError where error.status == .forbidden {
            return accessDeniedPage(identity, updates: updates)
        } catch let error as any AbortError where error.status == .locked {
            return unlockPage(req, path: root, identity: identity, updates: updates)
        }
    }
    /// A projekt csevegése teljes oldalon (`/<projekt>/?chat`, a Loghoz és a fájllistához hasonlóan: közös fejléc, Vissza):
    /// fölül a jelenlévők, alatta a teljes csevegés napokra bontva, alul az űrlap. Csak belépve (mint a csevegés máshol).
    /// Az oldaltérkép csevegés-szekciójával azonos szerkezet: a sitemap.js küldi az üzenetet és frissít élőben.
    @Sendable func chatPageResponse(_ req: Request, project: String, identity: SessionInfo) async throws -> Response {
        let root = try WorksheetPath([project])
        guard let me = identity.user?.name else { return redirect("/login?next=" + encodeQuery(root.chatAddress)) }
        let back = TrackLive.returnAddress(req.query[String.self, at: "from"], project: project)
        do {
            let (chat, labels) = try await req.application.threadPool.runIfActive { () throws -> (SitemapChat, [String]) in
                let messages = try store.chat(project: project, user: identity.user, unlocks: identity.unlocks)
                let page = chatPage(messages, older: req.query[Int.self, at: "older"] ?? 0)
                var chat = SitemapChat(project: project, messages: page.messages, updates: live.pages.subscribe(.chat(project)))
                chat.earlier = page.earlier
                chat.older = page.older
                let people = live.projectPeople(project)
                chat.people = people.users
                chat.guests = people.guests
                chat.members = store.projectMembers(project)
                chat.editorsButton = identity.user?.role == .admin || chat.members.contains(me)
                chat.admin = identity.user?.role == .admin
                return (chat, store.folderTitles([project]))
            }
            let encoded = WorksheetPath.encodeSegment(project)
            let failed = req.query[String.self, at: "err"] == "chat"
            return htmlPage(title: "Chat · \(labels.first ?? project)", body: """
                \(siteHeader(path: encoded, project: project, user: identity.user, csrf: identity.csrf, back: back, labels: labels, here: "/" + encoded + "/?map", next: root.chatAddress))
                <script type="module" src="/sitemap.js?v=42"></script>
                <main class="shell sitemap chat-page" id="sitemap" data-csrf="\(token(req))" data-folder="\(encoded)" data-editable="false" data-manage="false" data-member="true" data-view="chat">
                  <div class="page-heading chat-page-heading"><h1>\(uiIcon("comment"))Chat</h1>\
                <input type="search" class="chat-search" data-chat-search placeholder="Keresés a csevegésben…" aria-label="Keresés a csevegésben" hidden data-needs-script>\
                <button type="button" class="button small chat-log-start" data-chat-log aria-pressed="false" title="Üzenetek a Logba (kijelölés)" hidden data-needs-script>Logba</button></div>
                  \(sitemapChatSection(chat, me: me, sheet: nil, csrf: token(req), failed: failed, full: true, from: req.query[String.self, at: "from"]))
                </main>
                """)
        } catch let error as any AbortError where error.status == .unauthorized {
            return redirect("/login?next=" + encodeQuery(root.chatAddress))
        } catch let error as any AbortError where error.status == .forbidden {
            return accessDeniedPage(identity, updates: live.pages.subscribe(.index))
        } catch let error as any AbortError where error.status == .locked {
            return unlockPage(req, path: root, identity: identity, updates: live.pages.subscribe(.index))
        }
    }
    live.onAccessChange = { [weak track] in track?.dropConnections() }
    live.onProjectAccess = { [weak track] project in track?.projectAccessChanged(project) }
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

    // Saját Google-fiók összekötése (Fiókom): ugyanaz a folyamat, de visszatéréskor a bejelentkezett fiókhoz kötődik a
    // cím (`google-link`: a felhasználó neve), nem beléptet.
    app.get("account", "google") { req async throws -> Response in
        guard let google else { throw Abort(.notFound) }
        let identity = try session(req, store: store)
        guard let user = identity.user, try store.user(named: user.name) != nil else { return redirect("/login?next=/account") }
        let state = GoogleSignIn.secret(), nonce = GoogleSignIn.secret(), verifier = GoogleSignIn.secret()
        for (key, value) in zip(googleKeys, [state, nonce, verifier, "/account"]) { req.session.data[key] = value }
        req.session.data["google-link"] = user.name
        return redirect(google.authorizationURL(redirect: google.redirect(for: req, secure: secure),
                                                state: state, nonce: nonce, verifier: verifier))
    }

    app.get("login", "google", "callback") { req async throws -> Response in
        guard let google else { throw Abort(.notFound) }
        let pending = req.hasSession ? googleKeys.map { req.session.data[$0] } : [nil, nil, nil, nil]
        let linking = req.hasSession ? req.session.data["google-link"] : nil
        if req.hasSession { (googleKeys + ["google-link"]).forEach { req.session.data[$0] = nil } }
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
        let googleIdentity: GoogleSignIn.Identity
        do {
            let form = google.tokenRequest(code: code, redirect: google.redirect(for: req, secure: secure), verifier: verifier)
            googleIdentity = try google.verifiedIdentity(idToken: try await google.exchange(req, form), nonce: nonce)
        } catch {
            req.logger.warning("Google sign-in failed: \((error as? any AbortError)?.reason ?? String(describing: error))")
            return try await failed("A Google-bejelentkezés nem sikerült. Próbáld újra.")
        }
        let email = googleIdentity.email, subject = googleIdentity.subject
        if let linking {
            // Összekötés: csak ugyanabban a bejelentkezett munkamenetben, amelyik elindította.
            guard try session(req, store: store).user?.name == linking else { return redirect("/login?next=/account") }
            do {
                _ = try await req.application.threadPool.runIfActive { try store.linkOwnGoogle(name: linking, email: email, subject: subject) }
            } catch let error as any AbortError where error.status == .conflict {
                return redirect("/account?err=google-taken")
            }
            live.accountChanged()
            googlePhotoAfterSignIn(req, name: linking, picture: googleIdentity.picture, google: google, store: store, live: live)
            return redirect("/account?ok=google")
        }
        guard let user = try await req.application.threadPool.runIfActive({ try store.user(google: email, subject: subject) }) else {
            // Ismeretlen fiók: ha a hozzáférés-kérés be van kapcsolva, a kérelem oldalára jut (a cím a munkamenetben marad).
            if try await req.application.threadPool.runIfActive({ try store.accessRequestState(email: email) }) != .closed {
                req.session.data["google-request"] = email
                req.session.data["google-request-picture"] = googleIdentity.picture
                return redirect("/login/request")
            }
            return try await failed("A(z) \(email) Google-fiókhoz nem tartozik ThinkNodes-fiók. Kérd meg az adminisztrátort, hogy rendelje hozzá a fiókodhoz.")
        }
        try await signIn(req, user: user, google: email)
        live.signedIn(user.name)
        googlePhotoAfterSignIn(req, name: user.name, picture: googleIdentity.picture, google: google, store: store, live: live)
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
            let picture = req.session.data["google-request-picture"]
            try await req.application.threadPool.runIfActive { try store.requestAccess(email: email, name: form.name, picture: picture) }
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
        live.signedIn(user.name)
        // A Google-fiókhoz kötött felhasználó jelszavas belépéskor is a profilképét kapja avatarnak (a tárolt képcímmel).
        if let google, user.google != nil { googlePhotoAfterSignIn(req, name: user.name, picture: nil, google: google, store: store, live: live) }
        return redirect(next)
    }

    app.post("logout") { req -> Response in
        struct Form: Content { var csrf: String }
        try verify(req, token: req.content.decode(Form.self).csrf)
        track.endSession(req.session.id?.string)
        live.endSession(req.session.id?.string)
        if let name = req.session.data["user"] { live.signedOut(name) }
        req.session.destroy()
        return redirect("/")
    }

    // `HEAD /` (élő-e figyelés: a fejlesztői előnézet, egy monitor): azonnal válaszol, a főoldalt nem készíti el. Enélkül
    // a GET kezelője futna, és sok projektnél a másodpercenkénti figyelés is lefoglalná a szervert (2026-12-01).
    app.on(.HEAD) { _ -> Response in
        Response(status: .ok, headers: ["Content-Type": "text/html; charset=utf-8", "Cache-Control": "no-store"])
    }
    app.get { req async throws -> Response in
        let identity = try session(req, store: store)
        if try await req.application.threadPool.runIfActive({ try store.settings().requireLogin }) && identity.user == nil { return redirect("/login") }
        let updates = live.pages.subscribe(.index)
        let projects = try await req.application.threadPool.runIfActive {
            try store.list(user: identity.user, rootsOnly: true, unlocks: identity.unlocks).map { item -> ProjectCard in
                let access = try store.access(item.path, sheet: item.worksheet, user: identity.user, unlocks: identity.unlocks)
                return ProjectCard(path: item.path, worksheet: item.worksheet, access: access, edited: store.lastEdited(project: item.path.parts[0]), picture: store.projectPictureDate(item.path.parts[0]), thumbnail: store.thumbnailStamp(item.path),
                                   count: access.readable ? try store.childSheetCount(item.path, user: identity.user, unlocks: identity.unlocks) : 0,
                                   title: store.folderTitles([item.path.parts[0]]).first.flatMap { $0 == item.path.parts[0] ? nil : $0 } ?? item.worksheet.title)
            }
        }
        // Lap nélküli projekt (csak fájlok, almappák): mappakártya, a mappalistát nyitja.
        let folders = try await req.application.threadPool.runIfActive {
            store.sheetlessProjects(user: identity.user, unlocks: identity.unlocks).map { item in
                (path: item.path, access: item.access,
                 count: item.access.readable ? (try? store.childSheetCount(item.path, user: identity.user, unlocks: identity.unlocks)) ?? 0 : 0)
            }
        }
        // Közösségi előnézet: a főoldalon fix kép (Public/social.png), tartalom nélkül.
        let social = WebAsset.origin(of: req).map {
            SocialMeta(title: "ThinkNodes", description: "Közös ötletvászon: munkalapok, dobozok és vonalak, közös szerkesztéssel.",
                       url: $0 + "/", image: $0 + "/social.png")
        }
        return indexPage(projects, folders: folders, session: identity, dataFolder: store.dataDirectoryPath, updates: updates, social: social,
                         createFailed: req.query[String.self, at: "err"] == "new")
    }

    app.get("open") { req async throws -> Response in
        guard let input = req.query[String.self, at: "path"],
              let path = try? worksheetPath(input.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            return missingPage(try session(req, store: store))
        }
        // Mappa: a mappa címe; a mappa egy lapja (`mappa/lapnév`): a lap címe (docs/url-plan.md). A laplinkek és a dobozcímek
        // (`#object-…`) is ide mutatnak, mert a tárolt út alapján csak a lemez dönti el, mappa vagy lap. A többi kulcs
        // (pl. a Log nézet-kulcsai) megy tovább.
        let resolved = try await req.application.threadPool.runIfActive { try store.sheetPath(path.parts) }
        let address = resolved.parts == path.parts ? resolved.folderAddress : resolved.address
        let rest = query(req, removing: ["path"])
        return redirect(rest.isEmpty ? address : address + (address.contains("?") ? "&" : "?") + rest.dropFirst())
    }

    let mcpAccess = McpAccess(file: store.dataRoot.appendingPathComponent(".mcp.json"))
    configureAdmin(app, store: store, live: live, google: google != nil, mcp: mcpAccess, googleSignIn: google)
    configureAccount(app, store: store, live: live, track: track.track, passwordAttempts: passwordAttempts, google: google != nil, googleSignIn: google)
    // MCP-végpont külső AI-nak (docs/mcp-kozponti-vegpont-plan.md): `POST /mcp` a munkamenet nélküli gyökéren, a tokenoldal a Fiók alatt.
    configureMcp(application, pages: app, store: store, live: live, track: track.track, access: mcpAccess,
                 clientAddress: { passwordAttempts.address($0) },
                 session: { req in let identity = try session(req, store: store); return (identity.user, identity.csrf) },
                 verify: { req, token in try verify(req, token: token) })

    /// A lap szerkesztője (docs/url-plan.md: a mappa címe query nélkül, vagy `?page=<lap>`). A `path` feloldott lap (a
    /// lapfájl neve ismert): a mentés mindig ennek a kifejezett címére megy (`data-path`), akkor is, ha a mappa címén nyílt.
    /// `fallback`: a mappa főlapja nem nyitható meg (nincs, vagy nem olvasható) – ilyenkor ez a válasz (az oldaltérkép).
    @Sendable func editorResponse(_ req: Request, path: WorksheetPath, identity: SessionInfo,
                                  fallback: (@Sendable () async throws -> Response)? = nil) async throws -> Response {
        let updates = live.pages.subscribe(.editor(path.url))
        let user = identity.user
        let worksheet: Worksheet
        do {
            worksheet = try await req.application.threadPool.runIfActive { try store.load(path, user: user, unlocks: identity.unlocks) }
        } catch let error as any AbortError where error.status == .notFound {
            if let fallback { return try await fallback() }
            return missingPage(identity, updates: live.pages.subscribe(.index))
        } catch let error as any AbortError where error.status == .unauthorized {
            return redirect("/login?next=" + encodeQuery(path.address))
        } catch let error as any AbortError where error.status == .forbidden {
            if let fallback { return try await fallback() }
            return accessDeniedPage(identity, updates: live.pages.subscribe(.index))
        } catch let error as any AbortError where error.status == .locked {
            return unlockPage(req, path: path, identity: identity, editing: true, updates: live.pages.subscribe(.index))
        }
        let labels = try await req.application.threadPool.runIfActive { store.folderTitles(path.parts) + (path.isMain ? [] : [worksheet.title]) }
        let (access, local, storedPrefs, siblings) = try await req.application.threadPool.runIfActive {
            (try store.access(path, sheet: worksheet, user: user, unlocks: identity.unlocks),
             [assets + "vendor/vue.js", assets + "lib/d3-zoom.js"].allSatisfy { FileManager.default.fileExists(atPath: $0) },
             try user.flatMap { try store.settings().preferences?[$0.name] },
             // A mappa látható lapjai (a fejléc lapléptető nyilaihoz).
             ((try? store.folderListing(path.folderMain, user: user, unlocks: identity.unlocks))?.sheets ?? []))
        }
        // Lapléptető a fejléc bal oldalán, az útvonal után: a mappa előző / következő lapja ábécérendben, elöl a főlap. Nem ér körbe: az első
        // lapról csak jobbra, az utolsóról csak balra lehet lépni; egy lapnál nincs nyíl. A súgóban a lap címe.
        let sheetNav: String = {
            // A megnyitott lap akkor is a sorban van, ha a listában nem látszik (rejtett főlap a mappa címén).
            var pages = siblings.map { (path: $0.path, title: $0.worksheet.title) }
            if !pages.contains(where: { $0.path.url == path.url }) {
                pages.append((path, worksheet.title))
            }
            pages.sort { $0.path.isMain != $1.path.isMain ? $0.path.isMain
                : ($0.path.sheet ?? "").localizedStandardCompare($1.path.sheet ?? "") == .orderedAscending }
            guard pages.count > 1, let index = pages.firstIndex(where: { $0.path.url == path.url }) else { return "" }
            func arrow(_ offset: Int, _ symbol: String, _ label: String) -> String {
                guard pages.indices.contains(index + offset) else { return "" }
                let item = pages[index + offset]
                return "<a class=\"\(headerButtonClass) sheet-step\" data-sheet-nav href=\"\(item.path.address)\" title=\"\(label): \(escaped(item.title))\" aria-label=\"\(label): \(escaped(item.title))\">\(uiIcon(symbol))</a>"
            }
            return "<nav class=\"sheet-nav\" aria-label=\"Lapok a mappában\">" + arrow(-1, "left", "Előző lap") + arrow(1, "right", "Következő lap") + "</nav>"
        }()
        // A lap oldaltérképes nézete: ide mutat a bezárás.
        let viewAddress = path.mapAddress
        // JavaScript nélkül a szerkesztő nem működik: a látogató azonnal a lap mappájának oldaltérképére kerül
        // (`<noscript>` + meta refresh a fejben, htmlPage `noScript`; a megtekintő mód megszűnt, 2026-12-03).
        let noScriptAddress = path.mapAddress
        // Aki olvashatja, de nem szerkesztheti (vendég publikus projektben, zárolt lap): csak olvasható szerkesztő
        // (`data-readonly`). Az író végpontok a szerveren is szerkesztési jogot kérnek.
        let readOnly = !access.editable
        // Szerveres .web-raszterezés (ServerRaster.swift): bekapcsolva és a projektben engedélyezve, szerkesztőnek.
        let serverRaster = !readOnly && path.parts.first.map { project in
            let state = store.serverRaster(project: project)
            return state.site && state.project && ServerRaster.shared.available
        } == true
        // Fejléc: a „Fel” a szülőmappába visz (annak főlapja a szerkesztőben), csak almappában.
        let upAddress = path.parts.count > 1 ? "/" + path.parts.dropLast().map(WorksheetPath.encodeSegment).joined(separator: "/") + "/" : nil
        let csrf = token(req)
        // .md fájl külön ablakban (docs/md-kulso-szerkeszto-plan.md): `?md=<doboz>`. Megosztható cím: aki a lapot olvashatja,
        // a GitHub-nézetet látja tartalomjegyzékkel (szkript nélkül is); aki szerkesztheti, mellette a forrást, élő
        // előnézettel és mentéssel (md-window.js).
        if let nodeID = req.query[String.self, at: "md"] {
            guard validSlug(nodeID), let node = worksheet.nodes.first(where: { $0.id == nodeID }) else {
                return missingPage(identity, updates: live.pages.subscribe(.index))
            }
            guard node.isTextFile, ["md", "markdown"].contains(node.file.map { ($0.filename ?? $0.asset).split(separator: ".").last.map { $0.lowercased() } ?? "" } ?? "") else {
                return missingPage(identity, updates: live.pages.subscribe(.index))
            }
            let source = try await req.application.threadPool.runIfActive { () throws -> String? in
                guard case .disk(let url) = try store.boxFile(path, id: nodeID, user: user, unlocks: identity.unlocks),
                      let data = try? Data(contentsOf: url), data.count <= markdownWindowLimit else { return nil }
                return String(decoding: data, as: UTF8.self)
            }
            let name = node.file?.displayName(image: false) ?? "Fájl"
            let editable = !readOnly && !(node.file?.isCommon ?? false)
            let document = source.map(markdownDocument)
            let toc = (document?.toc ?? []).map { "<li class=\"md-toc-\($0.level)\"><a href=\"#\($0.id)\">\($0.title)</a></li>" }.joined()
            let lines = source.map { $0.reduce(into: 1) { count, letter in if letter == "\n" { count += 1 } } } ?? 0
            return htmlPage(title: name, body: """
                <div class="editor-root">
                \(siteHeader(path: path.isMain ? path.folderURL : path.url, project: worksheet.title, user: user, csrf: csrf, editing: true, up: upAddress, here: viewAddress, main: path.isMain ? worksheet.title : nil, next: path.address))
                <main id="md-window" class="md-window\(editable ? " md-editing" : "")" data-path="\(path.url)" data-node="\(escaped(nodeID))" data-csrf="\(csrf)" data-rev="\(node.file?.rev ?? 0)" data-editable="\(editable)">
                  <div class="text-editor-bar"><strong>\(escaped(name))</strong><span class="text-editor-status" role="status">\(source == nil ? "A fájl nem tölthető be (legfeljebb \(markdownWindowLimit >> 20) MB)." : "\(lines) sor")</span>
                    \(editable ? "<button type=\"button\" class=\"button primary\" data-save disabled>\(uiIcon("save"))Mentés</button>" : "")
                    <a class="button" href="\(path.address)">\(uiIcon("file"))Vissza a lapra</a></div>
                  <div class="md-window-body">
                    <nav class="md-toc" aria-label="Tartalomjegyzék"><ol>\(toc)</ol></nav>
                    \(editable ? "<textarea class=\"md-window-source\" aria-label=\"A fájl forrása\" spellcheck=\"false\" disabled></textarea>" : "")
                    <article class="md-preview formatted-text md-github">\(document?.html ?? "")</article>
                  </div>
                </main></div>
                <script type="module" src="/md-window.js?v=5"></script>
                """, updates: live.pages.subscribe(.index), footer: false)
        }
        // Nagy szövegfájl külön ablakos szerkesztője (docs/node-types.md, text típus 5. pont): `?txt=<doboz>`.
        if let nodeID = req.query[String.self, at: "txt"] {
            guard !readOnly else { return redirect(path.address) }
            guard validSlug(nodeID), let node = worksheet.nodes.first(where: { $0.id == nodeID }), let file = node.file,
                  node.isTextFile, node.type != "table", node.type != "xlsx", !file.isCommon else {
                return missingPage(identity, updates: live.pages.subscribe(.index))
            }
            let name = file.displayName(image: false)
            return htmlPage(title: name, body: """
                <div class="editor-root">
                \(siteHeader(path: path.isMain ? path.folderURL : path.url, project: worksheet.title, user: user, csrf: csrf, editing: true, up: upAddress, here: viewAddress, main: path.isMain ? worksheet.title : nil, next: path.address))
                <main id="text-editor" class="text-editor" data-path="\(path.url)" data-node="\(escaped(nodeID))" data-csrf="\(csrf)" data-rev="\(file.rev ?? 0)" data-name="\(escaped(name))" data-limit="\(largeTextLimit)">
                  <div class="text-editor-bar"><strong>\(escaped(name))</strong><span class="text-editor-status" role="status">Betöltés…</span>
                    <button type="button" class="button primary" data-save disabled>\(uiIcon("save"))Mentés</button>
                    <a class="button" href="\(path.address)">\(uiIcon("file"))Vissza a lapra</a></div>
                  <textarea class="text-editor-area" aria-label="Fájl tartalma" spellcheck="false" disabled></textarea>
                  <noscript><p>A szerkesztőhöz JavaScript szükséges.</p></noscript>
                </main></div>
                <script type="module" src="/text-editor.js?v=2"></script>
                """, updates: live.pages.subscribe(.index), footer: false)
        }
        let loading = local ? "Szerkesztő betöltése…" : "A szerkesztőhöz futtasd a teljes ./build.sh parancsot."
        let prefs = storedPrefs ?? UserPreferences()
        let preferences = String(decoding: try JSONEncoder().encode(prefs), as: UTF8.self)
        // Közösségi előnézet (Open Graph): a megosztott laplink a szerkesztőre mutat, ezért itt is – csak belépés nélkül is
        // olvasható lapnál (mint az oldaltérképen), a lap saját címével és képével.
        let publicSheet = try await req.application.threadPool.runIfActive { store.publiclyReadable(path) }
        let social: SocialMeta? = publicSheet && SocialImage.available ? WebAsset.origin(of: req).map { origin in
            SocialMeta(title: worksheet.title, description: worksheet.text.map(plainSummary) ?? "Munkalap a ThinkNodesban.",
                       url: origin + path.address, image: origin + "/api/social/" + path.url + "?v=\(worksheet.revision)")
        } : nil
        return htmlPage(title: worksheet.title, body: """
            <div class="editor-root">
            \(siteHeader(path: path.isMain ? path.folderURL : path.url, project: worksheet.title, user: user, csrf: csrf, editing: true, up: upAddress, labels: labels, here: viewAddress, main: path.isMain ? worksheet.title : nil, steps: sheetNav, next: path.address))
            <main id="editor" data-themes="\(escaped(themeJSON))" data-preferences="\(escaped(preferences))" data-path="\(path.url)" data-folder="\(path.folderURL)" data-csrf="\(csrf)" data-motion-rate="\(motionRate)" data-role="\(user?.role.rawValue ?? "guest")"\(store.webScripts.project(path.parts[0])?.contains(.fullscreen) == true ? " data-web-fullscreen" : "") data-user="\(escaped(user?.name ?? ""))" data-manage="\(access.manageable && user?.role != .guest)" data-protected="\(access.protectedByPassword)" data-readonly="\(readOnly)"\(serverRaster ? " data-server-raster=\"true\"" : "")\(readOnly ? " data-readonly-reason=\"" + escaped(access.editDenial(user: user) ?? "") + "\"" : "")>
              <p class="canvas-status editor-loading" role="status">\(loading)</p>
              <noscript><p>A szerkesztőhöz JavaScript szükséges.</p><a href="\(escaped(noScriptAddress))">A mappa oldala</a></noscript>
            </main></div>
            """, scripts: local, updates: updates, social: social, footer: false, noScript: noScriptAddress)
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

    // A `since` sorszám óta történt mentések különbségei (docs/szinkron-modositasok-plan.md 4.4): a lemaradt kliens
    // pótlása a szobanaplóból; 410, ha a napló nem ér vissza addig (a kliens ekkor a teljes lapot kéri).
    app.get("api", "worksheet-changes", "**") { req async throws -> Response in
        struct Changes: Encodable { let revision: Int; let patches: [WorksheetPatch] }
        let identity = try session(req, store: store)
        let path = try await store.sheetPath(req)
        guard let since = req.query[Int.self, at: "since"] else { throw Abort(.badRequest) }
        let found = try await req.application.threadPool.runIfActive {
            try live.changes(path, since: since, user: identity.user, unlocks: identity.unlocks)
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.withoutEscapingSlashes]
        let result = response(String(decoding: try encoder.encode(Changes(revision: found.revision, patches: found.patches)), as: UTF8.self),
                              type: "application/json; charset=utf-8")
        result.headers.replaceOrAdd(name: .cacheControl, value: "no-store")
        return result
    }

    // Feltöltés különbségként (docs/szinkron-modositasok-plan.md 4.1–4.2): a szerkesztő a nyugtázott lapjához képesti
    // módosításait küldi (`id`, `base`); a válasz az új sorszám, a `base` óta történt különbségek és ami kimaradt.
    app.post("api", "worksheet-patch", "**") { req async throws -> Response in
        let identity = try session(req, store: store)
        let user = identity.user
        guard user != nil || req.hasSession else { throw Abort(.unauthorized) }
        try verify(req, token: req.headers.first(name: "X-CSRF-Token"))
        let submitted = try req.content.decode(WorksheetPatch.self)
        guard let client = req.headers.first(name: "X-Worksheet-Client") else { throw Abort(.badRequest) }
        let path = try await store.exactSheetPath(req)
        let outcome = try await req.application.threadPool.runIfActive {
            try live.patch(path, patch: submitted, user: user, client: client, unlocks: identity.unlocks)
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.withoutEscapingSlashes]
        let result = response(String(decoding: try encoder.encode(outcome), as: UTF8.self), type: "application/json; charset=utf-8")
        result.headers.replaceOrAdd(name: .cacheControl, value: "no-store")
        return result
    }

    // A keretek kicsik (mozgás, foglalás: 512 bájt alatt); a gépelt szöveg élő kerete lehet nagyobb (TypingFrame.limit).
    application.webSocket("api", "motion", "**", maxFrameSize: WebSocketMaxFrameSize(integerLiteral: TypingFrame.limit)) { req, socket in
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
            let target: String?
            /// `group`: a többes kijelölés dobozai; `handover`: válasz a kijelölés elkérésére (azonosító, `answer`).
            let nodes: [String]?
            /// `grab`: a csoporttal húzott szabad végű vonalak (a többiek látványához).
            let edges: [String]?
            /// `select`: szűkített válasz (csak a saját sor).
            let slim: Bool?
            let handover: String?
            let answer: Bool?
            /// Szinkronellenőrzés (8. fázis): a kliens nyugtázott lapjának sorszáma és tartalomkódja; `healed`: az előző
            /// eltérés utáni újratöltés eredménye (naplózásra).
            let check: SyncCheck?
            let healed: SyncHealed?
        }
        let path = try await store.sheetPath(req)
        let sessions = req.application.sessions
        guard let cookie = req.cookies[sessions.configuration.cookieName],
              let token = req.headers.first(name: "X-CSRF-Token") else { throw Abort(.forbidden) }
        let form = try req.content.decode(Form.self)
        guard ["poll", "select", "view-select", "leave", "checkpoint", "resign", "ping", "status", "present", "present-goto", "unpresent", "ready", "group", "grab", "handover"].contains(form.action),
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
                                  away: action == "snapshot" ? nil : form.away, mode: form.mode, session: cookie.string, target: form.target,
                                  nodes: form.nodes.map { Array($0.prefix(2_000)) }, edges: form.edges.map { Array($0.prefix(2_000)) },
                                  handover: form.handover, answer: form.answer,
                                  check: action == "poll" ? form.check : nil, healed: action == "poll" ? form.healed : nil,
                                  slim: form.slim == true)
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

    // Csevegés projektenként (csak bejelentkezve): GET az előzmények, POST {text} új üzenet, POST {delete} törlés.
    // A dátumok ISO 8601 alakban mennek; az új / törölt üzenet a WebSocketen is megy a projekt szobáinak, és az
    // oldaltérképek csevegés-csatornáját is ébreszti.
    @Sendable func chatProject(_ req: Request) throws -> String {
        guard let raw = req.parameters.get("project") else { throw Abort(.notFound) }
        let path = try store.sheetPath([raw])
        return path.parts[0]
    }
    // A keret (`chatFrame`) a hívónál készül: a generikus kódolás nem lehet az izolált helyi függvényben (Swift 6.4:
    // „capture of non-Sendable type 'T.Type'” – SendableMetatypes).
    @Sendable func announceChat(_ project: String, _ frame: String) throws {
        live.broadcastChat(project: project, message: frame)
        live.pages.publish(.chat, at: try WorksheetPath([project]))
    }
    app.get("api", "chat", ":project") { req async throws -> Response in
        let identity = try session(req, store: store)
        let project = try chatProject(req)
        let messages = try await req.application.threadPool.runIfActive {
            try store.chat(project: project, user: identity.user, unlocks: identity.unlocks)
        }
        return try chatResponse(messages)
    }
    app.post("api", "chat", ":project") { req async throws -> Response in
        struct Form: Content { var text: String?; var delete: String? }
        let identity = try session(req, store: store)
        try verify(req, token: req.headers.first(name: "X-CSRF-Token"))
        let project = try chatProject(req)
        let form = try req.content.decode(Form.self)
        struct Deleted: Encodable { let id: String; let deleted = true }
        if let id = form.delete {
            try await req.application.threadPool.runIfActive { try store.deleteChat(project: project, id: id, user: identity.user, unlocks: identity.unlocks) }
            try announceChat(project, chatFrame(Deleted(id: id)))
            return try chatResponse(Deleted(id: id))
        }
        let message = try await req.application.threadPool.runIfActive {
            try store.postChat(project: project, text: form.text ?? "", user: identity.user, unlocks: identity.unlocks)
        }
        try announceChat(project, chatFrame(message))
        return try chatResponse(message)
    }

    // Csevegés űrlappal (az oldaltérkép csevegés-szekciója, szkript nélkül is), utána vissza az oldaltérképre (`sheet`: a
    // mutatott lap). Saját üzenetnél a projekt csevegése olvasott.
    app.post("api", "chat-form", ":project") { req async throws -> Response in
        struct Form: Content { var text: String?; var sheet: String?; var csrf: String; var full: String?; var delete: String?; var older: Int? }
        let identity = try session(req, store: store)
        let form = try req.content.decode(Form.self)
        try verify(req, token: form.csrf)
        let project = try chatProject(req)
        // A Chat oldalról (`full`) oda vissza, az oldaltérképről az oldaltérképre.
        let back = form.full == "1" ? "/" + WorksheetPath.encodeSegment(project) + "/?chat" + (form.older.map { $0 > 0 ? "&older=\($0)" : "" } ?? "")
            : mapAddress(WorksheetPath.encodeSegment(project), page: form.sheet)
        // Törlés (a Chat oldal üzenetenkénti űrlapja): mint a /api/chat `delete` mezője.
        if let id = form.delete {
            struct Deleted: Encodable { let id: String; let deleted = true }
            do {
                try await req.application.threadPool.runIfActive { try store.deleteChat(project: project, id: id, user: identity.user, unlocks: identity.unlocks) }
                try announceChat(project, chatFrame(Deleted(id: id)))
            } catch let error as any AbortError where error.status != .internalServerError && error.status != .unauthorized {
                return redirect(back + "&err=chat#sitemap-chat")
            }
            return redirect(back + "#sitemap-chat")
        }
        guard let text = form.text else { throw Abort(.badRequest) }
        do {
            let message = try await req.application.threadPool.runIfActive { () throws -> ChatMessage in
                let message = try store.postChat(project: project, text: text, user: identity.user, unlocks: identity.unlocks)
                try? store.markChatRead(project: project, time: message.time, user: identity.user, unlocks: identity.unlocks)
                return message
            }
            try announceChat(project, chatFrame(message))
        } catch let error as any AbortError where error.status != .internalServerError && error.status != .unauthorized {
            return redirect(back + "&err=chat#sitemap-chat")
        }
        return redirect(back + "#sitemap-chat")
    }

    // Oldaltérkép-látogató jelentkezése (sitemap.js, 20 mp-enként; `leave`: a lap bezárult – sendBeacon, ezért a CSRF a
    // törzsben). A Felhasználók szekcióban ő is látszik; vendég csak a számban. Csak aki a projektet olvashatja.
    app.post("api", "sitemap-presence", ":project") { req async throws -> Response in
        struct Form: Content { var client: String; var leave: String?; var csrf: String?; var away: String?; var folder: String?; var view: String? }
        let identity = try session(req, store: store)
        let form = try req.content.decode(Form.self)
        if identity.user != nil { try verify(req, token: form.csrf) }
        guard form.client.count <= 64, form.client.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" }) else { throw Abort(.badRequest) }
        let project = try chatProject(req)
        let (readable, color, avatar) = try await req.application.threadPool.runIfActive { () -> (Bool, String, Int) in
            let readable = store.projectReadable(project, user: identity.user, unlocks: identity.unlocks)
            let settings = try? store.settings()
            let name = identity.user?.name
            return (readable, name.flatMap { settings?.color(for: $0) } ?? "#888888", name.flatMap { settings?.preferences?[$0]?.avatar } ?? 1)
        }
        guard readable else { throw Abort(.forbidden) }
        // A nézett mappa (a projekt utáni útvonal) és a fókusz: a jelenlévő felugró adataihoz.
        let folder = String((form.folder ?? "").prefix(300))
        live.visit(project: project, client: form.client, user: identity.user, color: color, avatar: avatar, leaving: form.leave == "1",
                   away: form.away == "1", folder: folder, view: form.view == "chat" ? "chat" : "map",
                   session: req.cookies[req.application.sessions.configuration.cookieName]?.string)
        // A bejelentkezett látogatónak szóló meghívók (meghívás a munkalapra): az oldaltérkép sávot mutat.
        guard let name = identity.user?.name, form.leave != "1" else { return Response(status: .noContent) }
        struct Pending: Content { let invites: [SheetInvite] }
        let pending = live.invites(for: name, project: WorksheetPath.encodeSegment(project))
        if pending.isEmpty { return Response(status: .noContent) }
        let response = Response()
        try response.content.encode(Pending(invites: pending))
        response.headers.replaceOrAdd(name: .cacheControl, value: "no-store")
        return response
    }

    // Meghívás a munkalapra (docs/google-avatar-plan.md, 9. pont): a küldő (`sheet`: az ő lapja) a projektben jelen lévő
    // felhasználót hívja oda; `view`: a küldő nézete (x, y, szélesség, magasság), „Odamegyek” után a címzett ezt látja.
    app.post("api", "invite", ":project") { req async throws -> Response in
        struct Form: Content { var to: String; var sheet: String; var view: [Double]? }
        let identity = try session(req, store: store)
        guard let user = identity.user else { throw Abort(.unauthorized) }
        try verify(req, token: req.headers.first(name: "X-CSRF-Token"))
        let project = try chatProject(req)
        let form = try req.content.decode(Form.self)
        let invite = try await req.application.threadPool.runIfActive { () throws -> SheetInvite in
            let path = try store.sheetPath(url: form.sheet.hasPrefix("/") ? String(form.sheet.dropFirst()) : form.sheet)
            guard path.parts.first == project else { throw Abort(.badRequest) }
            return try live.invite(path, to: form.to, from: user, unlocks: identity.unlocks, view: form.view, agent: false)
        }
        struct Sent: Content { let id: String }
        let response = Response()
        try response.content.encode(Sent(id: invite.id))
        return response
    }

    // A meghívó megválaszolása (`accept`: „Odamegyek”, különben „Most nem”).
    app.post("api", "invite-answer", ":project") { req async throws -> HTTPStatus in
        struct Form: Content { var id: String; var accept: Bool }
        let identity = try session(req, store: store)
        guard let user = identity.user else { throw Abort(.unauthorized) }
        try verify(req, token: req.headers.first(name: "X-CSRF-Token"))
        _ = try chatProject(req)
        let form = try req.content.decode(Form.self)
        try live.answerInvite(id: form.id, user: user, accept: form.accept)
        return .noContent
    }

    // Az oldaltérkép csevegés-szekciója önmagában (HTML-darab): új üzenetnél a sitemap.js csak ezt kéri le, nem az egész
    // oldalt. `?sheet=`: a mutatott lap (az űrlap visszatérési címéhez).
    app.get("api", "chat-section", ":project") { req async throws -> Response in
        let identity = try session(req, store: store)
        guard let me = identity.user?.name else { throw Abort(.unauthorized) }
        let project = try chatProject(req)
        // `full`: a Chat oldal (`/<projekt>/?chat`) szekciója – a teljes csevegés, napokra bontva.
        let full = req.query[String.self, at: "full"] == "1"
        let chat = try await req.application.threadPool.runIfActive { () throws -> SitemapChat in
            let messages = try store.chat(project: project, user: identity.user, unlocks: identity.unlocks)
            let page = chatPage(messages, older: full ? req.query[Int.self, at: "older"] ?? 0 : 0)
            var chat = SitemapChat(project: project, messages: full ? page.messages : Array(messages.suffix(30)), updates: live.pages.subscribe(.chat(project)))
            chat.earlier = full ? page.earlier : 0
            chat.older = full ? page.older : 0
            let people = live.projectPeople(project)
            chat.people = people.users
            chat.guests = people.guests
            chat.members = store.projectMembers(project)
            chat.editorsButton = identity.user?.role == .admin || chat.members.contains(me)
            chat.admin = identity.user?.role == .admin
            return chat
        }
        let result = response(sitemapChatSection(chat, me: me, sheet: req.query[String.self, at: "sheet"], csrf: token(req), full: full,
                                                  from: req.query[String.self, at: "from"].map { TrackLive.returnAddress($0, project: project) }), type: "text/html; charset=utf-8")
        result.headers.replaceOrAdd(name: .cacheControl, value: "no-store")
        return result
    }

    // A projekt csevegése olvasva eddig az üzenetig ({time: ISO 8601}): a Fiókom oldal olvasatlan említéseihez (chat.js `markRead`).
    app.post("api", "chat-read", ":project") { req async throws -> HTTPStatus in
        struct Form: Content { var time: String }
        let identity = try session(req, store: store)
        try verify(req, token: req.headers.first(name: "X-CSRF-Token"))
        let project = try chatProject(req)
        let form = try req.content.decode(Form.self)
        guard let time = ISO8601DateFormatter().date(from: form.time) else { throw Abort(.badRequest) }
        try await req.application.threadPool.runIfActive { try store.markChatRead(project: project, time: time, user: identity.user, unlocks: identity.unlocks) }
        return .noContent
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

    // Új munkalap egy meglévő mappában (`Lapnev.thnode`); a `**` a mappa címe.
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
        return ["path": path.url, "address": path.address]
    }
    app.post("api", "create", use: createNamed)
    app.post("api", "create", "**", use: createNamed)
    // Ugyanez űrlappal (szkript nélkül): siker után a szerkesztő, hibánál vissza (`back`, `err=new`).
    @Sendable func createForm(_ req: Request) async throws -> Response {
        struct Form: Content { let kind: String; let name: String; let back: String?; let csrf: String }
        let identity = try session(req, store: store)
        let form = try req.content.decode(Form.self)
        try verify(req, token: form.csrf)
        guard let kind = WorksheetStore.NewItem(rawValue: form.kind) else { throw Abort(.badRequest) }
        let parent = req.parameters.getCatchall().map { $0.removingPercentEncoding ?? $0 }
        let back = form.back.flatMap { $0.hasPrefix("/") && !$0.hasPrefix("//") && !$0.contains("\\") ? $0 : nil } ?? "/"
        do {
            let path = try await req.application.threadPool.runIfActive {
                try store.createNamed(kind, in: parent, name: form.name, user: identity.user, unlocks: identity.unlocks)
            }
            live.pages.publish(.structure, at: path)
            return redirect(path.address)
        } catch let error as any AbortError where error.status != .internalServerError {
            if error.status == .unauthorized { return redirect("/login?next=" + encodeQuery(back)) }
            return redirect(back + (back.contains("?") ? "&" : "?") + "err=new")
        }
    }
    app.post("api", "create-form", use: createForm)
    app.post("api", "create-form", "**", use: createForm)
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
        return ["path": path.url, "address": path.address]
    }

    /// Mappa, lap vagy projekt átnevezése után a rá mutató laplinkek az új helyre (közös szerkesztésen át, hogy a nyitott
    /// szerkesztők is megkapják) – a többi projekt lapjain is, az átnevező jogaival (a nem írható lap kimarad, mint a .web
    /// átnevezésénél). Visszaadja azoknak a lapoknak a címét, amelyeket nem sikerült menteni.
    @Sendable func updateFolderLinks(project: String, from old: [String], to new: [String], identity: SessionInfo) -> [String] {
        store.folderLinkUpdates(project: project, from: old, to: new, hosts: Set([identity.host].compactMap { $0 })).compactMap { item in
            (try? live.update(item.path, sheet: item.sheet, user: identity.user, client: nil, unlocks: identity.unlocks)) == nil ? item.path.url : nil
        }
    }

    /// A projekt egy mappája az áthelyezés céljaként (`value`: a mappa címe, `/` elválasztással, mint a `page` mező).
    @Sendable func moveTarget(_ value: String?, in folder: WorksheetPath) throws -> WorksheetPath {
        let parts = (value ?? "").split(separator: "/").map { String($0).removingPercentEncoding ?? String($0) }
        guard let target = try? WorksheetPath(parts), target.parts[0] == folder.parts[0] else {
            throw Abort(.badRequest, reason: "Áthelyezni csak a projekt egy mappájába lehet.")
        }
        return target
    }
    /// Fájl áthelyezése: a rá mutató dobozok az új helyre (közös szerkesztésen át). A nem mentett lapok címe.
    @Sendable func moveFile(_ folder: WorksheetPath, _ name: String, to value: String?, identity: SessionInfo) throws -> [String] {
        let target = try moveTarget(value, in: folder)
        let updates = try store.moveFolderFile(folder, named: name, to: target, user: identity.user, unlocks: identity.unlocks)
        live.pages.publish(.attachments, at: target)
        return updates.compactMap { item in
            (try? live.update(item.path, sheet: item.sheet, user: identity.user, client: nil, unlocks: identity.unlocks)) == nil ? item.path.url : nil
        }
    }
    /// Almappa áthelyezése: a rá (és a benne lévőkre) mutató laplinkek és fájlhivatkozások az új helyre.
    @Sendable func moveFolder(_ folder: WorksheetPath, _ name: String, to value: String?, identity: SessionInfo) throws -> WorksheetPath {
        let target = try moveTarget(value, in: folder)
        let moved = try store.moveSubfolder(folder, named: name, to: target, user: identity.user, unlocks: identity.unlocks)
        if moved.old.url != moved.new.url {
            _ = updateFolderLinks(project: folder.parts[0], from: moved.old.parts, to: moved.new.parts, identity: identity)
            live.pages.publish(.structure, at: target)
        }
        return moved.new
    }

    // Mappalista kezelése: fájl átnevezése, lomtárba tétele, publikus joga; almappa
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
            case "move-file":
                let failed = try moveFile(folder, form.name, to: form.value, identity: identity)
                if !failed.isEmpty { req.logger.warning("File move: references not updated in \(failed)") }
            case "move-folder":
                return try moveFolder(folder, form.name, to: form.value, identity: identity).url
            case "new-folder":
                // Lap nélküli almappa (mappa feltöltése, Public/folder-upload.js): a `name` a megjelenített név.
                return try store.createSubfolder(folder, named: form.name, user: user, unlocks: unlocks).folderURL
            default: throw Abort(.badRequest)
            }
            return nil
        }
        live.pages.publish(form.action.hasSuffix("folder") ? .structure : .attachments, at: folder)
        return result.map { ["path": $0] } ?? [:]
    }

    // Az oldaltérkép fájlkezelő űrlapjai (szkript nélkül is): vissza az oldaltérképre (`page`: a mappa címe, `sheet`: a
    // mutatott lap) a Fájlok szekcióhoz; hibánál `files=<ok>` (FileFailure: rögzített kódok, a címből szöveg nem kerül az
    // oldalra).
    // .web átnevezése után a többi lap rá mutató linkjei az új nevet kapják. Ahol valaki kijelölve tartja a dobozt (vagy a
    // lap nem írható), a doboz kimarad: az eredmény ezeknek a lapoknak a címe (a szerkesztő és az oldaltérkép jelzi).
    @Sendable func relinkWeb(_ usages: [WorksheetStore.Usage], to renamed: String, skipping own: String? = nil, user: User?, unlocks: Set<String>) -> [String] {
        var failed: [String] = []
        for usage in usages where usage.sheet != own {
            guard let sheet = try? store.sheetPath(url: usage.sheet),
                  var board = try? store.load(sheet, user: user, unlocks: unlocks) else { failed.append(usage.title); continue }
            for index in board.nodes.indices where usage.nodes.contains(board.nodes[index].id) {
                board.nodes[index].link?.target = renamed
            }
            do { _ = try live.update(sheet, sheet: board, user: user, client: nil, unlocks: unlocks) } catch { failed.append(usage.title) }
        }
        return failed
    }
    @Sendable func sitemapReturn(_ page: String?, _ sheet: String?, failed: FileFailure? = nil) -> Response {
        let folder = page.flatMap { try? WorksheetPath($0.split(separator: "/").map { String($0).removingPercentEncoding ?? String($0) }) }
        guard let folder else { return redirect("/") }
        return redirect(mapAddress(folder.folderURL, page: sheet) + (failed.map { "&err=file-" + $0.rawValue } ?? "") + "#sitemap-tree")
    }
    // Fájl átnevezése, publikus joga, lomtárba tétele (a régi mappalista helyi menüje helyett).
    app.post("api", "folder-form", "**") { req async throws -> Response in
        struct Form: Content { let action: String; let name: String; let value: String?; let page: String?; let sheet: String?; let csrf: String }
        let identity = try session(req, store: store)
        let form = try req.content.decode(Form.self)
        try verify(req, token: form.csrf)
        let folder = try WorksheetPath(req.parameters.getCatchall())
        let (user, unlocks) = (identity.user, identity.unlocks)
        do {
            try await req.application.threadPool.runIfActive {
                switch form.action {
                case "rename-file":
                    let value = (form.value ?? "").trimmingCharacters(in: .whitespaces)
                    guard value != form.name else { return }
                    try store.renameFolderFile(folder, from: form.name, to: value, user: user, unlocks: unlocks)
                case "public-file":
                    try store.setFolderFilePublic(folder, named: form.name, publicAccess: form.value == "true", user: user, unlocks: unlocks)
                case "trash-file":
                    try store.trashFolderFile(folder, named: form.name, user: user, unlocks: unlocks)
                case "rename-folder":
                    // A megadott név a megjelenített név; a mappára mutató laplinkek az új címet kapják.
                    let renamed = try store.renameSubfolder(folder, named: form.name, to: form.value ?? "", user: user, unlocks: unlocks)
                    _ = updateFolderLinks(project: folder.parts[0], from: folder.parts + [form.name.precomposedStringWithCanonicalMapping],
                                          to: renamed.parts, identity: identity)
                case "trash-folder":
                    try store.trashSubfolder(folder, named: form.name, user: user, unlocks: unlocks)
                case "move-file":
                    _ = try moveFile(folder, form.name, to: form.value, identity: identity)
                case "move-folder":
                    _ = try moveFolder(folder, form.name, to: form.value, identity: identity)
                default: throw Abort(.badRequest)
                }
            }
        } catch let error as any AbortError where error.status != .internalServerError && error.status != .unauthorized {
            req.logger.notice("Folder form \(form.action) failed: \(error.reason)")
            return sitemapReturn(form.page, form.sheet, failed: FileFailure(error))
        }
        live.pages.publish(form.action.hasSuffix("folder") ? .structure : .attachments, at: folder)
        return sitemapReturn(form.page, form.sheet)
    }
    // Feltöltés űrlappal (szkript nélkül; fájlonként legfeljebb 12 MiB, együtt 64 MiB): a fájlok a mappába kerülnek.
    // Szkripttel a sitemap.js fájlonként tölt fel (/api/attachment, nagy fájlnál /api/folder-upload).
    app.on(.POST, "api", "upload-form", "**", body: .collect(maxSize: "64mb")) { req async throws -> Response in
        struct Form: Content { var files: [File]?; var page: String?; var sheet: String?; var csrf: String }
        let identity = try session(req, store: store)
        guard identity.user != nil else { throw Abort(.unauthorized) }
        let form = try req.content.decode(Form.self)
        try verify(req, token: form.csrf)
        let path = try await store.sheetPath(req)
        let files = (form.files ?? []).filter { !$0.filename.isEmpty }
        if files.isEmpty { return sitemapReturn(form.page, form.sheet, failed: .empty) }
        if !files.allSatisfy({ $0.data.readableBytes <= 12 * 1024 * 1024 }) { return sitemapReturn(form.page, form.sheet, failed: .large) }
        do {
            try await req.application.threadPool.runIfActive {
                for file in files {
                    _ = try store.storeAttachment(Data(buffer: file.data), named: file.filename, at: path, user: identity.user, unlocks: identity.unlocks)
                }
            }
        } catch let error as any AbortError where error.status != .internalServerError {
            req.logger.notice("Upload form failed: \(error.reason)")
            return sitemapReturn(form.page, form.sheet, failed: FileFailure(error))
        }
        live.pages.publish(.attachments, at: path)
        return sitemapReturn(form.page, form.sheet)
    }

    // Nagy fájl (12 MiB fölött) feltöltése a mappalistába: a törzs streamelve kerül a lemezre (legfeljebb 4 GiB).
    app.on(.POST, "api", "folder-upload", "**", body: .stream) { req async throws -> Response in
        let identity = try session(req, store: store)
        try verify(req, token: req.headers.first(name: "X-CSRF-Token"))
        // Mappa- vagy lapcím (a szerkesztő a lap címét küldi): a lap a saját mappájába tölt.
        let folder = try await store.sheetPath(req).folderMain
        guard var name = req.query[String.self, at: "name"]?.precomposedStringWithCanonicalMapping else { throw Abort(.badRequest) }
        // `unique=1` (a szerkesztő vászna): foglalt névnél sorszámos szabad név; a válasz a végleges nevet adja.
        if req.query[String.self, at: "unique"] == "1" {
            let requested = name
            name = try await req.application.threadPool.runIfActive {
                try store.freeUploadName(folder, named: requested, user: identity.user, unlocks: identity.unlocks)
            }
        }
        let stored = name
        let temporary = try await req.application.threadPool.runIfActive {
            try store.beginFolderUpload(folder, named: stored, user: identity.user, unlocks: identity.unlocks)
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
                try store.finishFolderUpload(folder, temporary: temporary, named: stored, user: identity.user, unlocks: identity.unlocks)
            }
        } catch {
            // Csak a saját, félbemaradt ideiglenes fájl törlődik.
            try? FileManager.default.removeItem(at: temporary)
            throw error
        }
        live.pages.publish(.attachments, at: folder)
        let response = Response(status: .created)
        try response.content.encode(["name": stored])
        return response
    }

    // Élő .web ablak közös állapota a lap elhagyásakor (Public/editor.js `saveLiveView`, keepalive kérés – a teljes lap
    // mentése bezáráskor nem biztos): csak ennek az egy doboznak az aloldala és görgetése íródik át. A saját kijelölés
    // (a távozó még fogja a dobozt) nem akadályoz.
    app.post("api", "web-view", "**") { req async throws -> HTTPStatus in
        let identity = try session(req, store: store)
        try verify(req, token: req.headers.first(name: "X-CSRF-Token"))
        struct View: Decodable { let id: String; let page: String?; let scroll: [Double]? }
        let view = try req.content.decode(View.self)
        let path = try await store.sheetPath(req)
        try await req.application.threadPool.runIfActive { () throws -> Void in
            var sheet = try store.load(path, user: identity.user, unlocks: identity.unlocks)
            guard let index = sheet.nodes.firstIndex(where: { $0.id == view.id }), sheet.nodes[index].link?.kind == .web else {
                throw Abort(.notFound)
            }
            var page: String? = nil
            if let value = view.page, Idea.validWebPage(value) { page = value }
            var scroll: Point? = nil
            if let values = view.scroll, values.count == 2 {
                let point = Point(x: values[0], y: values[1])
                if point.isValid, point.x >= 0, point.y >= 0, point.x > 0 || point.y > 0 { scroll = point }
            }
            let node = sheet.nodes[index]
            guard node.webPage != page || node.webScroll != scroll else { return }
            sheet.nodes[index].webPage = page
            sheet.nodes[index].webScroll = scroll
            _ = try live.update(path, sheet: sheet, user: identity.user, client: nil, unlocks: identity.unlocks, ownSelections: true)
        }
        return .noContent
    }

    // Dobozok rendezése a szerkesztőnek (docs/vonalvezetes-plan.md 7.): állapot nélküli számolás. A szerkesztő a lap
    // pillanatnyi állapotát küldi (a mentés formájában) az elrendezés nevével és a körrel (kijelölt dobozok vagy egy
    // konténer tartalma); a válasz a megváltozott dobozok helye és mérete, valamint az elmozdult szabad vonalvégek.
    app.on(.POST, "api", "arrange", body: .collect(maxSize: "13mb")) { req async throws -> ArrangeResponse in
        _ = try session(req, store: store)
        try verify(req, token: req.headers.first(name: "X-CSRF-Token"))
        let request = try req.content.decode(ArrangeRequest.self)
        guard Worksheet.arrangeLayouts.contains(request.layout), (request.only?.count ?? 0) <= 5_000 else { throw Abort(.badRequest) }
        return try await req.application.threadPool.runIfActive { request.answer() }
    }

    // A kereső parancsai (Public/commands.js: /ellenőrzés, /vázlat): állapot nélküli vizsgálat a lap pillanatnyi
    // állapotából, mint a rendezés (a szerkesztő a lapot küldi, a válasz a check_sheet jelentése vagy a lap vázlata).
    app.on(.POST, "api", "inspect", body: .collect(maxSize: "13mb")) { req async throws -> Response in
        _ = try session(req, store: store)
        try verify(req, token: req.headers.first(name: "X-CSRF-Token"))
        let request = try req.content.decode(InspectRequest.self)
        guard SheetInspection.kinds.contains(request.kind) else { throw Abort(.badRequest) }
        guard let data = try await req.application.threadPool.runIfActive({ SheetInspection.answer(request.sheet, kind: request.kind) }) else {
            throw Abort(.internalServerError)
        }
        return Response(status: .ok, headers: ["Content-Type": "application/json; charset=utf-8"], body: .init(data: data))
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
            // Kézi mentés: a lap bélyegképe most elkészül (bent ülő résztvevők mellett is), és az oldaltérkép kártyája frissül.
            store.scheduleThumbnail(path, after: 0, urgent: true)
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
            // Visszaállított állapot: mint a kézi mentésnél, a bélyegkép azonnal (a lap képe egészében változhat).
            store.scheduleThumbnail(path, after: 0, urgent: true)
            return try worksheetResponse(worksheet)
        default: throw Abort(.badRequest)
        }
    }

    app.post("api", "text") { req async throws -> Response in
        try verify(req, token: req.headers.first(name: "X-CSRF-Token"))
        let form = try req.content.decode(MarkdownForm.self)
        // A .md fájldoboz a szövege elejét küldi (filePreviewLimit: 1 000 000 karakter) – a korábbi 100 000 bájtos korlát a
        // 100 KB fölötti fájlon „Payload Too Large” hibát adott; most a külön ablakéval azonos (4 MB).
        guard form.text.utf8.count <= markdownWindowLimit else { throw Abort(.payloadTooLarge) }
        // Markdown csak a .md fájldobozban van, a GitHub-nézettel (githubMarkdownHTML).
        let html = form.text.utf8.count > 16_384
            ? try await req.application.threadPool.runIfActive { githubMarkdownHTML(form.text, places: true) } : githubMarkdownHTML(form.text, places: true)
        return response(html, type: "text/html; charset=utf-8")
    }

    // A .md külön ablakának élő előnézete (md-window.js): a GitHub-nézet a címsorok azonosítójával és a tartalomjegyzékkel;
    // a teljes fájl (a dobozénál nagyobb korláttal), a szálkészleten.
    app.post("api", "text", "page") { req async throws -> MarkdownPageResponse in
        try verify(req, token: req.headers.first(name: "X-CSRF-Token"))
        let form = try req.content.decode(MarkdownForm.self)
        guard form.text.utf8.count <= markdownWindowLimit else { throw Abort(.payloadTooLarge) }
        return try await req.application.threadPool.runIfActive {
            let document = markdownDocument(form.text)
            return MarkdownPageResponse(html: document.html, toc: document.toc)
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
                // A horgonyos vonalak a tárolt horgony-helyekkel (pillanatkép, ennek híján a .web előnézete).
                var svg = boardSVG(worksheet, siteHost: host, assetBase: "/" + path.url, linkBase: path.folderURL, mode: mode, fileText: { $0.file.flatMap { texts[$0.textKey] } },
                                   anchors: store.webAnchors(worksheet, at: path))
                // Szeletelt passzív .web kép: a doboz minden látható szelete (különben csak a bal felső látszana).
                svg = store.plainTiles(svg, sheet: worksheet, path: path)
                // Laplinkes előnézet-dobozok: a céllap bélyegképe (WebP) a teljes rajza helyett.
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

    // A lap 16 : 10-es rajza (SVG; a bélyegkép forrása is), a revízióval, a móddal és a szerver
    // indulásával azonosítva: változatlan lapnál a böngésző 304-et kap, a több megabájtos kép nem készül el és nem megy át
    // újra.
    app.get("api", "preview", "**") { req async throws -> Response in
        let identity = try session(req, store: store)
        let path = try await store.sheetPath(req)
        let revision = try await req.application.threadPool.runIfActive { try store.load(path, user: identity.user, unlocks: identity.unlocks).revision }
        let tag = "\"d\(revision)-\(siteMode(req) ?? "auto")-\(serverStartTag)\""
        if req.headers.first(name: .ifNoneMatch) == tag {
            return Response(status: .notModified, headers: ["ETag": tag, "Cache-Control": "private, no-cache"])
        }
        let svg = try await req.application.threadPool.runIfActive {
            try store.preview(path, user: identity.user, unlocks: identity.unlocks, mode: siteMode(req))
        }
        let result = response(svg, type: "image/svg+xml; charset=utf-8")
        result.headers.replaceOrAdd(name: .eTag, value: tag)
        result.headers.replaceOrAdd(name: .cacheControl, value: "private, no-cache")
        return result
    }

    // A lap bélyegképe (PreviewRaster, 16 : 10, fix méret): minden kártya és a laplinkes előnézet-doboz képe. A fájl
    // idejével és méretével azonosítva (304, ha nem változott). Eszköz nélkül a lap rajza megy helyette.
    app.get("api", "thumbnail", "**") { req async throws -> Response in
        let identity = try session(req, store: store)
        let path = try await store.sheetPath(req)
        let mode = siteMode(req)
        switch try await req.application.threadPool.runIfActive({ try store.thumbnailState(path, user: identity.user, unlocks: identity.unlocks, mode: mode) }) {
        case .ready(let file):
            let values = try? file.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
            let tag = "\"t\(Int((values?.contentModificationDate ?? Date()).timeIntervalSince1970 * 1000))-\(values?.fileSize ?? 0)\""
            if req.headers.first(name: .ifNoneMatch) == tag {
                return Response(status: .notModified, headers: ["ETag": tag, "Cache-Control": "private, no-cache"])
            }
            let result = try await req.streamFile(file)
            result.headers.replaceOrAdd(name: .contentType, value: "image/webp")
            result.headers.replaceOrAdd(name: .eTag, value: tag)
            result.headers.replaceOrAdd(name: .cacheControl, value: "private, no-cache")
            return result
        case .pending:
            // A kép a háttérben készül: addig egy üres, 16 : 10-es helyettesítő (nem tárolható); az elkészülte után az
            // oldal élő frissítése az új címmel kéri újra.
            let result = response(##"<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 16 10" width="400" height="250"><rect width="16" height="10" fill="#8882"/></svg>"##,
                                  type: "image/svg+xml; charset=utf-8")
            result.headers.replaceOrAdd(name: .cacheControl, value: "no-store")
            return result
        case .unavailable:
            // Eszköz nélkül (vagy sikertelen konvertálásnál) a lap rajza megy helyette.
            let svg = try await req.application.threadPool.runIfActive { try store.preview(path, user: identity.user, unlocks: identity.unlocks, mode: mode, detail: .stored) }
            return response(svg, type: "image/svg+xml; charset=utf-8")
        }
    }

    // A projekt saját képe (Projekt beállítások; a főoldal és a Fiókom kártyája), a fájl idejével azonosítva.
    // A felhasználó Google-profilképe mint avatar (UserPhotos.swift): csak bejelentkezve (a vendég az ikont látja).
    // A cím `?v=` értéke a kép ideje, ezért hosszan gyorsítótárazható.
    app.get("avatar", ":name") { req async throws -> Response in
        let identity = try session(req, store: store)
        guard identity.user != nil, let name = req.parameters.get("name"),
              let photo = try await req.application.threadPool.runIfActive({ try store.photo(of: name) }) else { throw Abort(.notFound) }
        let response = Response(status: .ok, body: .init(data: photo.data))
        response.headers.replaceOrAdd(name: .contentType, value: photo.type)
        response.headers.replaceOrAdd(name: .cacheControl, value: req.query[String.self, at: "v"] == nil ? "private, no-cache" : "private, max-age=31536000, immutable")
        response.headers.replaceOrAdd(name: "X-Content-Type-Options", value: "nosniff")
        response.headers.replaceOrAdd(name: "Content-Security-Policy", value: "sandbox; default-src 'none'")
        return response
    }

    app.get("api", "project-picture", ":project") { req async throws -> Response in
        let identity = try session(req, store: store)
        guard let raw = req.parameters.get("project") else { throw Abort(.notFound) }
        let project = try store.sheetPath([raw]).parts[0]
        guard let file = try await req.application.threadPool.runIfActive({ try store.projectPicture(project, user: identity.user, unlocks: identity.unlocks) })
        else { throw Abort(.notFound) }
        let values = try? file.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
        let tag = "\"p\(Int((values?.contentModificationDate ?? Date()).timeIntervalSince1970 * 1000))-\(values?.fileSize ?? 0)\""
        if req.headers.first(name: .ifNoneMatch) == tag {
            return Response(status: .notModified, headers: ["ETag": tag, "Cache-Control": "private, no-cache"])
        }
        let result = try await req.streamFile(file)
        result.headers.replaceOrAdd(name: .contentType, value: "image/webp")
        result.headers.replaceOrAdd(name: .eTag, value: tag)
        result.headers.replaceOrAdd(name: .cacheControl, value: "private, no-cache")
        return result
    }

    // Közösségi előnézet képe (Open Graph `og:image`): a lap rajza 1200 × 630-as PNG-ként, csak belépés nélkül is olvasható
    // (publikus) lapról – a jogot névtelen látogatóként nézi (WorksheetStore.socialImage), a kérő fiókjától függetlenül.
    app.get("api", "social", "**") { req async throws -> Response in
        guard let path = try? await store.sheetPath(req) else { throw Abort(.notFound) }
        guard let file = try? await req.application.threadPool.runIfActive({ try store.socialImage(path) }) else { throw Abort(.notFound) }
        let result = try await req.streamFile(file)
        result.headers.replaceOrAdd(name: .contentType, value: "image/png")
        result.headers.replaceOrAdd(name: .cacheControl, value: "public, max-age=3600")
        result.headers.replaceOrAdd(name: "X-Content-Type-Options", value: "nosniff")
        return result
    }

    // Egy doboz önálló rajza (a tartalmas dobozok nyugalmi képe a szerkesztőben): `?id=<doboz>`.
    // Az ETag a rajz tartalmi kulcsa: változatlan doboznál 304; a szerkesztő a címbe is beleteszi a saját kulcsát (`v`).
    app.get("api", "box-svg", "**") { req async throws -> Response in
        let identity = try session(req, store: store)
        let path = try await store.sheetPath(req)
        guard let id = req.query[String.self, at: "id"], validSlug(id) else { throw Abort(.badRequest) }
        let mode = siteMode(req)
        let raw = req.query[String.self, at: "raw"] == "1", fontZoom = min(4, max(-4, req.query[Int.self, at: "fz"] ?? 1))
        let webkit = req.query[String.self, at: "wk"] == "1"
        let (svg, tag) = try await req.application.threadPool.runIfActive {
            try store.boxDrawing(path, node: id, user: identity.user, unlocks: identity.unlocks, mode: mode, raw: raw, fontZoom: fontZoom, webkit: webkit)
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
        return redirect(form.edit == "1" ? path.address : path.mapAddress)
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
            // Lap átnevezése: a rá mutató laplinkek (`mappa/lapnév`) az új nevet kapják, mint a mappa átnevezésénél.
            if action.action == "rename", let result, result.parts == path.parts, let old = path.sheet, let new = result.sheet, old != new {
                let failed = updateFolderLinks(project: path.parts[0], from: path.parts + [old], to: path.parts + [new], identity: identity)
                if !failed.isEmpty { req.logger.warning("Sheet rename: links not updated in \(failed)") }
            }
            // Lap áthelyezése másik mappába: a rá mutató laplinkek az új helyre.
            if action.action == "move", let result, let old = path.sheet, let new = result.sheet, result.parts + [new] != path.parts + [old] {
                let failed = updateFolderLinks(project: path.parts[0], from: path.parts + [old], to: result.parts + [new], identity: identity)
                if !failed.isEmpty { req.logger.warning("Sheet move: links not updated in \(failed)") }
            }
            return result
        }
        return ["path": result?.url ?? "", "folder": result?.folderURL ?? "", "map": result?.mapAddress ?? "/"]
    }

    // A lap „Áthelyezés…” ablakának célmappái (cards.js): a lap projektjének mappái, a megjelenített nevük útvonalával.
    app.get("api", "move-targets", "**") { req async throws -> [[String: String]] in
        let identity = try session(req, store: store)
        let user = try identity.editor()
        let project = req.parameters.getCatchall().first ?? ""
        return try await req.application.threadPool.runIfActive {
            try store.projectFolders(project, user: user, unlocks: identity.unlocks).map { ["path": $0.path.folderURL, "title": $0.titles.joined(separator: " / ")] }
        }
    }

    // A lap műveletei űrlappal (az oldaltérkép mutatott lapjának „Tulajdonságok” menüje, szkript nélkül is): átnevezés, főlap,
    // lomtárba. Utána vissza az oldaltérképre (`page`: a mappa), a lappal; hibánál `err=sheet`.
    app.post("api", "sheet-form", "**") { req async throws -> Response in
        struct Form: Content { let action: String; let value: String?; let page: String?; let csrf: String }
        let identity = try session(req, store: store)
        let user = try identity.editor()
        let form = try req.content.decode(Form.self)
        try verify(req, token: form.csrf)
        guard ["rename", "main", "delete", "hide", "freeze"].contains(form.action) else { throw Abort(.badRequest) }
        let path = try await store.sheetPath(req)
        let page = form.page.flatMap { try? WorksheetPath($0.split(separator: "/").map { String($0).removingPercentEncoding ?? String($0) }) } ?? path.folderMain
        func address(_ sheet: WorksheetPath?, failed: Bool = false) -> String {
            mapAddress(page.folderURL, page: sheet.map { sheetRelative($0, to: page) }) + (failed ? "&err=sheet" : "")
        }
        do {
            let result = try await req.application.threadPool.runIfActive { () throws -> WorksheetPath? in
                let result = try live.manage(path, operation: DocumentAction(scope: "sheet", action: form.action, value: form.value), user: user, unlocks: identity.unlocks)
                // Átnevezés: a rá mutató laplinkek is az új nevet kapják (mint az /api/document-nél).
                if form.action == "rename", let result, result.parts == path.parts, let old = path.sheet, let new = result.sheet, old != new {
                    _ = updateFolderLinks(project: path.parts[0], from: path.parts + [old], to: path.parts + [new], identity: identity)
                }
                return result
            }
            return redirect(address(form.action == "delete" ? nil : (result ?? path)))
        } catch let error as any AbortError where error.status != .internalServerError && error.status != .unauthorized {
            req.logger.notice("Sheet form \(form.action) failed: \(error.reason)")
            return redirect(address(path, failed: true))
        }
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
        // Vissza az oldaltérképre, nyitott beállítás- és szerkesztők-panellel; a `team` értéke a művelet eredménye.
        let back = mapAddress(path.folderURL, page: form.sheet) + "&tab=set&team="
        do {
            _ = try await req.application.threadPool.runIfActive {
                try live.manage(path, operation: DocumentAction(scope: "project", action: form.action, value: form.name), user: user, unlocks: identity.unlocks)
            }
        } catch let error as any AbortError where error.status != .internalServerError {
            req.logger.notice("Editor \(form.action) failed: \(error.reason)")
            return redirect(back + encodeQuery("!" + form.name) + "#sitemap-editors")
        }
        return redirect(back + encodeQuery((form.action == "grant" ? "+" : "-") + form.name) + "#sitemap-editors")
    }

    // A Projekt beállítások gombjai űrlappal (oldaltérkép, szkript nélkül is): láthatóság, jelszó, zárolás, elrejtés,
    // rögzítés – a projekt főlapján (a projekt szabálya). Utána vissza az oldaltérképre (`tab=set`); hibánál `err=set`.
    app.post("api", "document-form", ":project") { req async throws -> Response in
        struct Form: Content { var action: String; var value: String?; var sheet: String?; var csrf: String }
        let identity = try session(req, store: store)
        let user = try identity.editor()
        let form = try req.content.decode(Form.self)
        try verify(req, token: form.csrf)
        guard ["mode", "password", "freeze", "hide", "pin", "ai", "raster", "scripts", "picture", "rename", "delete"].contains(form.action), let raw = req.parameters.get("project") else { throw Abort(.badRequest) }
        let path = try store.sheetPath([raw])
        var back = mapAddress(path.folderURL, page: form.sheet)
        let operation = DocumentAction(scope: "project", action: form.action,
            value: form.action == "password" ? form.value ?? "" : form.action == "scripts" ? try webPermissionNames(req) : form.value)
        do {
            if form.action == "picture" {
                // A projekt saját képe: a választott képből átméretezett önálló másolat; üres érték: automatikus.
                let name = form.value.flatMap { $0.isEmpty ? nil : $0 }
                try await req.application.threadPool.runIfActive { try store.setProjectPicture(path.parts[0], file: name, user: user, unlocks: identity.unlocks) }
                live.pages.publish(.structure, at: try WorksheetPath([path.parts[0]]))
            } else {
                let moved = try await req.application.threadPool.runIfActive { () throws -> WorksheetPath? in
                    let moved = try live.manage(path, operation: operation, user: user, unlocks: identity.unlocks)
                    // A projekt átnevezése: a projekt abszolút laplinkjei (`/regi/...`) az új névre (mint az /api/document-nél).
                    if form.action == "rename", let moved, moved.parts[0] != path.parts[0] {
                        _ = updateFolderLinks(project: moved.parts[0], from: [path.parts[0]], to: [moved.parts[0]], identity: identity)
                    }
                    return moved
                }
                if form.action == "scripts" { await webPermissionsChanged(path.parts[0], store: store, live: live) }
                // Átnevezés után a projekt új címe (a mappa neve is változik); törlés után a főoldal.
                if form.action == "rename", let moved { back = mapAddress(WorksheetPath.encodeSegment(moved.parts[0])) }
                if form.action == "delete" { return redirect("/") }
            }
        } catch let error as any AbortError where error.status != .internalServerError {
            req.logger.notice("Project setting \(form.action) failed: \(error.reason)")
            return redirect(back + "&tab=set&err=set")
        }
        return redirect(back + "&tab=set")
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

    // Munkalapfájl (.thnode) feltöltése új lapként a mappába (oldaltérkép: „Feltöltés” gomb és ráejtett fájl, sitemap.js);
    // a `**` a mappa címe, `?name=` a fájlnév. A lap neve a fájlnévből, foglaltnál sorszámmal (WorksheetStore.uploadSheet).
    app.on(.POST, "api", "sheet-upload", "**", body: .collect(maxSize: "13mb")) { req async throws -> [String: String] in
        let identity = try session(req, store: store)
        try verify(req, token: req.headers.first(name: "X-CSRF-Token"))
        let folder = try WorksheetPath(req.parameters.getCatchall().map { $0.removingPercentEncoding ?? $0 })
        guard let name = req.query[String.self, at: "name"]?.precomposedStringWithCanonicalMapping, let body = req.body.data else { throw Abort(.badRequest) }
        let bytes = Data(body.readableBytesView)
        let path = try await req.application.threadPool.runIfActive {
            try store.uploadSheet(bytes, named: name, in: folder.parts, user: identity.user, unlocks: identity.unlocks)
        }
        live.pages.publish(.structure, at: path)
        return ["path": path.url, "sheet": path.sheet ?? path.name]
    }
    // Ugyanez űrlappal (szkript nélkül, több fájl): utána az oldaltérkép az utolsó feltöltött lappal; hibánál
    // `err=up` (egy sem sikerült) vagy `err=up-part` (nem mind).
    app.on(.POST, "api", "sheet-upload-form", "**", body: .collect(maxSize: "64mb")) { req async throws -> Response in
        struct Form: Content { var files: [File]?; var csrf: String }
        let identity = try session(req, store: store)
        let form = try req.content.decode(Form.self)
        try verify(req, token: form.csrf)
        let folder = try WorksheetPath(req.parameters.getCatchall().map { $0.removingPercentEncoding ?? $0 })
        let back = mapAddress(folder.folderURL)
        guard identity.user != nil else { return redirect("/login?next=" + encodeQuery(back)) }
        let files = (form.files ?? []).filter { !$0.filename.isEmpty }
        var placed: [WorksheetPath] = [], failed = files.isEmpty ? 1 : 0
        for file in files {
            do {
                let bytes = Data(buffer: file.data), name = file.filename.precomposedStringWithCanonicalMapping
                placed.append(try await req.application.threadPool.runIfActive {
                    try store.uploadSheet(bytes, named: name, in: folder.parts, user: identity.user, unlocks: identity.unlocks)
                })
            } catch let error as any AbortError where error.status != .internalServerError {
                req.logger.notice("Sheet upload failed: \(error.reason)")
                failed += 1
            }
        }
        if let last = placed.last { live.pages.publish(.structure, at: last) }
        guard let last = placed.last else { return redirect(back + "&err=up") }
        return redirect(mapAddress(folder.folderURL, page: last.sheet ?? last.name) + (failed > 0 ? "&err=up-part" : ""))
    }

    // Projektcsomag: export, valamint import feltöltés → (jelszó) → jóváhagyás lépésekben.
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

    // Projektcsomag letöltése űrlappal (szkript nélkül, a Projekt beállításokból): a válasz maga a ZIP; hibánál vissza a
    // beállításokhoz (`package=error`).
    app.post("api", "package", "export-form", "**") { req async throws -> Response in
        struct Form: Content { var scope: String?; var versions: String?; var external: String?; var navigation: String?; var password: String?; var again: String?; var csrf: String }
        let identity = try session(req, store: store)
        let form = try req.content.decode(Form.self)
        try verify(req, token: form.csrf)
        let path = try await store.sheetPath(req)
        let back = mapAddress(path.folderURL) + "&tab=set&err=pack#sitemap-settings"
        let password = form.password.flatMap { $0.isEmpty ? nil : $0 }
        if let password, password.count < 12 || password != form.again { return redirect(back) }
        let options = PackageExportRequest(scope: form.scope == "sheet" ? "sheet" : "tree", versions: form.versions == "true",
                                           external: form.external == "copy" ? "copy" : "keep", password: password,
                                           navigation: form.navigation == "true")
        let file: URL
        do {
            file = try await req.application.threadPool.runIfActive {
                try store.exportPackage(path, options: options, user: identity.user, unlocks: identity.unlocks)
            }
        } catch let error as any AbortError where error.status != .internalServerError && error.status != .unauthorized {
            req.logger.notice("Package export form failed: \(error.reason)")
            return redirect(back)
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

    // Szkript nélküli projektimport (főoldal, `<noscript>`): sima űrlappal feltöltött ZIP (legfeljebb `plainImportLimit`),
    // utána szerver által rajzolt lapok – csomagjelszó (ha titkosított), átnézés (név, szerkesztők párosítása,
    // projektjelszó) –, végül az új projekt nyílik. A jog a törzs beolvasása előtt dől el (CODEX B7).
    @Sendable func importStep(_ req: Request, _ identity: SessionInfo, _ report: PackageReport, problem: String? = nil) -> Response {
        let csrf = identity.csrf ?? ""
        let error = problem.map { "<p class=\"error\" role=\"alert\">\(escaped($0))</p>" } ?? ""
        let content: String
        if report.reportNeedsPassword {
            content = """
                <p>A csomag titkosított. Add meg a csomagjelszót.</p>\(error)
                <form method="post" action="/api/package/unlock-form" class="stack">\(csrfInput(csrf))
                  <input type="hidden" name="token" value="\(escaped(report.reportToken))">
                  <label>Csomagjelszó<input type="password" name="password" autocomplete="off" required></label>
                  <div class="property-inline"><button class="button primary" type="submit">Megnyitás</button>\
                <button class="button" type="submit" form="package-cancel">Mégse</button></div>
                </form>
                """
        } else {
            let editors = report.reportEditors.map { editor in
                let options = ["<option value=\"\">— kimarad —</option>"] + report.reportUsers.map { user in
                    "<option value=\"\(escaped(user))\"\(user == editor.match ? " selected" : "")>\(escaped(user))</option>"
                }
                return "<label class=\"editor-membership\"><span>\(escaped(editor.name))</span><select name=\"editors[\(escaped(editor.name))]\" aria-label=\"Párosítás · \(escaped(editor.name))\">\(options.joined())</select></label>"
            }.joined()
            let warnings = report.reportWarnings.isEmpty ? "" : "<details class=\"package-warnings\"><summary>Figyelmeztetések (\(report.reportWarnings.count))</summary><ul>\(report.reportWarnings.map { "<li>\(escaped($0))</li>" }.joined())</ul></details>"
            let size = String(format: "%.1f MB", Double(report.reportBytes) / 1_048_576)
            content = """
                \(error)
                <form method="post" action="/api/package/commit-form" class="stack">\(csrfInput(csrf))
                  <input type="hidden" name="token" value="\(escaped(report.reportToken))">
                  <label>Projekt útvonalneve<input name="name" value="\(escaped(report.name ?? ""))" required></label>
                  <p class="muted">\(report.reportSheets) munkalap · \(report.reportFiles) fájl · \(size)</p>
                  \(warnings)
                  \(editors.isEmpty ? "" : "<fieldset class=\"stack\"><legend>Szerkesztők párosítása</legend>\(editors)</fieldset>")
                  <label>Projektjelszó (nem kötelező)<input type="password" name="projectPassword" autocomplete="new-password"></label>
                  <p class="muted">A tulajdonos te leszel. A csomag nem hoz jelszót; ha a projektet védeni akarod, itt adj meg egyet.</p>
                  <div class="property-inline"><button class="button primary" type="submit">Importálás</button>\
                <button class="button" type="submit" form="package-cancel">Mégse</button></div>
                </form>
                """
        }
        let page = htmlPage(title: "Projekt importálása · ThinkNodes", body: """
            \(siteHeader(user: identity.user, csrf: identity.csrf))
            <main class="shell narrow"><section class="panel stack"><h1>Projekt importálása</h1>\(content)
            <form id="package-cancel" method="post" action="/api/package/cancel-form">\(csrfInput(csrf))<input type="hidden" name="token" value="\(escaped(report.reportToken))"></form>
            </section></main>
            """)
        if problem != nil { page.status = .unprocessableEntity }
        return page
    }
    app.on(.POST, "api", "package", "import-form", body: .stream) { req async throws -> Response in
        let identity = try session(req, store: store)
        try await req.application.threadPool.runIfActive { try store.checkImportRights(nil, user: identity.user, unlocks: identity.unlocks) }
        guard let boundary = req.headers.contentType?.parameters["boundary"] else { throw Abort(.badRequest) }
        let body: ByteBuffer
        do {
            guard let collected = try await req.body.collect(max: plainImportLimit + 64 * 1024).get() else { throw Abort(.badRequest) }
            body = collected
        } catch let error as any AbortError where error.status == .payloadTooLarge {
            throw Abort(.payloadTooLarge, reason: "A csomag legfeljebb \(plainImportLimit / 1_048_576) MB lehet szkript nélkül; nagyobbat a szkriptes importálással (darabolt feltöltés) lehet.")
        }
        struct Form: Content { var csrf: String; var file: File }
        let form = try FormDataDecoder().decode(Form.self, from: body, boundary: boundary)
        try verify(req, token: form.csrf)
        let bytes = Data(buffer: form.file.data)
        guard !bytes.isEmpty else { throw Abort(.badRequest, reason: "Nincs kiválasztott fájl.") }
        let report = try await req.application.threadPool.runIfActive {
            try store.uploadPackage(bytes, target: nil, user: identity.user, unlocks: identity.unlocks)
        }
        return importStep(req, identity, report)
    }
    app.post("api", "package", "unlock-form") { req async throws -> Response in
        struct Form: Content { var csrf: String; var token: String; var password: String }
        let identity = try session(req, store: store)
        let form = try req.content.decode(Form.self)
        try verify(req, token: form.csrf)
        do {
            let report = try await passwordAttempts.attempt(req, target: "package:" + form.token) {
                try await req.application.threadPool.runIfActive {
                    try store.unlockPackage(PackageUnlock(token: form.token, password: form.password), user: identity.user, unlocks: identity.unlocks)
                }
            }
            return importStep(req, identity, report)
        } catch let error as any AbortError where error.status == .forbidden || error.status == .unauthorized || error.status == .tooManyRequests {
            return importStep(req, identity, PackageReport(passwordFor: form.token), problem: error.reason)
        }
    }
    app.post("api", "package", "commit-form") { req async throws -> Response in
        struct Form: Content { var csrf: String; var token: String; var name: String; var editors: [String: String]?; var projectPassword: String? }
        let identity = try session(req, store: store)
        let form = try req.content.decode(Form.self)
        try verify(req, token: form.csrf)
        let request = PackageCommit(token: form.token, name: form.name.trimmingCharacters(in: .whitespaces),
                                    editors: form.editors?.filter { !$0.value.isEmpty },
                                    projectPassword: form.projectPassword.flatMap { $0.isEmpty ? nil : $0 })
        let path = try await req.application.threadPool.runIfActive {
            try store.commitPackage(request, user: identity.user, unlocks: identity.unlocks)
        }
        live.pages.publish(.structure, at: path)
        return redirect("/open?path=" + path.url)
    }
    app.post("api", "package", "cancel-form") { req async throws -> Response in
        struct Form: Content { var csrf: String; var token: String }
        let identity = try session(req, store: store)
        let form = try req.content.decode(Form.self)
        try verify(req, token: form.csrf)
        try? await req.application.threadPool.runIfActive { try store.cancelPackage(form.token, user: identity.user) }
        return redirect("/")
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
        return ["path": path.url, "address": path.address]
    }

    app.post("api", "package", "cancel") { req async throws -> HTTPStatus in
        struct Cancel: Content { let token: String }
        let identity = try session(req, store: store)
        try verify(req, token: req.headers.first(name: "X-CSRF-Token"))
        let request = try req.content.decode(Cancel.self)
        try await req.application.threadPool.runIfActive { try store.cancelPackage(request.token, user: identity.user) }
        return .noContent
    }

    // Külső letöltések (linkelőnézet, YouTube-bélyegkép, .web betűk): csak nyilvános címről.
    let linkPreviews = LinkPreviews(root: store.dataRoot, eventLoopGroup: application.eventLoopGroup)
    application.lifecycle.use(LinkPreviewShutdown(previews: linkPreviews))
    application.lifecycle.use(RasterShutdown())
    application.middleware.use(RasterCORS())
    /// A .web külső webbetűinek tükrözése (WebFonts) az import után, a háttérben: ha került be betű, a nyitott szerkesztők
    /// élő ablakai újratöltődnek (a helyi másolattal).
    @Sendable func mirrorWebFonts(project: String, reference: String) {
        let previews = linkPreviews
        Task.detached(priority: .utility) {
            guard let result = await store.mirrorWebFonts(project: project, reference: reference, fetch: { url, accept, limit in
                await previews.asset(url, accept: accept, limit: limit)
            }) else { return }
            live.webUpdated(project: project, url: result.url, scripts: result.scripts)
        }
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
        mirrorWebFonts(project: path.parts[0], reference: info.reference)
        return info
    }

    // Meglévő .web frissítése (docs/web-frissites-plan.md 1.): teljes csere ZIP-ből, illetve egy fájl összefésülése
    // (`?web=<hivatkozás>&name=<fájlnév>`). A jog a beolvasás előtt dől el; utána a projekt nyitott szerkesztői jelzést
    // kapnak (az élő ablakok újratöltődnek).
    for (route, single) in [("web-replace", false), ("web-file", true)] {
        app.on(.POST, "api", PathComponent(stringLiteral: route), "**", body: .stream) { req async throws -> WebUpdateResult in
            let identity = try session(req, store: store)
            guard identity.user != nil || req.hasSession else { throw Abort(.unauthorized) }
            try verify(req, token: req.headers.first(name: "X-CSRF-Token"))
            let path = try await store.sheetPath(req)
            guard let web = req.query[String.self, at: "web"] else { throw Abort(.badRequest) }
            let name = req.query[String.self, at: "name"]
            if single && name == nil { throw Abort(.badRequest) }
            // `dir`: a .web egy mappája (üres: a gyökér) – oda kerül a fájl, keresés nélkül (oldaltérkép, terv 5.).
            let folder = req.query[String.self, at: "dir"].map { $0.split(separator: "/").map(String.init) }
            let project = path.parts[0]
            try await req.application.threadPool.runIfActive {
                try store.requireWebManageable(project: project, reference: web, user: identity.user, unlocks: identity.unlocks)
            }
            let limit = single ? WorksheetStore.webFileLimit : WebArchive.maximumArchive
            guard let body = try await req.body.collect(max: limit).get() else { throw Abort(.badRequest) }
            let bytes = Data(buffer: body)
            let result = try await req.application.threadPool.runIfActive {
                single ? try store.writeWebFile(bytes, named: name ?? "", project: project, reference: web, folder: folder, user: identity.user, unlocks: identity.unlocks)
                    : try store.replaceWeb(bytes, project: project, reference: web, user: identity.user, unlocks: identity.unlocks)
            }
            live.webUpdated(project: project, url: result.url, scripts: result.scripts)
            live.pages.publish(.structure, at: path)
            if !single { mirrorWebFonts(project: project, reference: web) }
            return result
        }
    }

    // A .web mappa elemei az oldaltérképen (terv 5.): új mappa, átnevezés, lomtárba – szkript nélkül is (űrlap, utána
    // vissza az oldaltérképre). `web`: a .web hivatkozása a projektben, `path`: az elem (új mappánál a szülő) útvonala a
    // .web-en belül. A feltöltés szkripttel megy (/api/web-file `dir` paraméterrel).
    app.post("api", "web-form", "**") { req async throws -> Response in
        struct Form: Content { let action: String; let web: String; let path: String?; let value: String?; let page: String?; let sheet: String?; let csrf: String }
        let identity = try session(req, store: store)
        let form = try req.content.decode(Form.self)
        try verify(req, token: form.csrf)
        let folder = try WorksheetPath(req.parameters.getCatchall())
        let project = folder.parts[0]
        let entry = (form.path ?? "").split(separator: "/").map(String.init)
        let (user, unlocks) = (identity.user, identity.unlocks)
        // A .web egésze (az oldaltérkép „⋯” menüjének gyökéreleme, döntés: 2026-12-06): átnevezés (a rá mutató linkek
        // minden lapon követik), lomtárba, nyilvános ki / be. Szkript nélkül is működik (sima űrlap).
        if ["web-rename", "web-trash", "web-public"].contains(form.action) {
            do {
                guard let user else { throw Abort(.forbidden) }
                let skipped = try await req.application.threadPool.runIfActive { () throws -> [String] in
                    switch form.action {
                    case "web-rename":
                        let usages = store.webUsage(form.web, project: project)
                        let renamed = try store.renameWeb(form.web, to: form.value ?? "", in: folder, user: user, unlocks: unlocks)
                        return relinkWeb(usages, to: renamed, user: user, unlocks: unlocks)
                    case "web-trash":
                        try store.trashWeb(form.web, in: folder, user: user, unlocks: unlocks)
                    default:
                        try store.setWebPresentation(WebPresentationSettings(reference: form.web, publicWeb: form.value == "public"),
                                                     in: folder, user: user, unlocks: unlocks)
                    }
                    return []
                }
                live.pages.publish(.structure, at: try WorksheetPath([project]))
                return sitemapReturn(form.page, form.sheet, failed: skipped.isEmpty ? nil : .busy)
            } catch let error as any AbortError where error.status != .internalServerError {
                req.logger.notice("Web form \(form.action) failed: \(error.reason)")
                return sitemapReturn(form.page, form.sheet, failed: FileFailure(error))
            }
        }
        let result: WebUpdateResult
        do {
            if user == nil { throw Abort(.forbidden) }
            result = try await req.application.threadPool.runIfActive {
                switch form.action {
                case "mkdir": try store.createWebFolder(entry, named: form.value ?? "", project: project, reference: form.web, user: user, unlocks: unlocks)
                case "rename": try store.renameWebEntry(entry, to: form.value ?? "", project: project, reference: form.web, user: user, unlocks: unlocks)
                case "trash": try store.trashWebEntry(entry, project: project, reference: form.web, user: user, unlocks: unlocks)
                default: throw Abort(.badRequest)
                }
            }
        } catch let error as any AbortError where error.status != .internalServerError {
            req.logger.notice("Web form \(form.action) failed: \(error.reason)")
            return sitemapReturn(form.page, form.sheet, failed: FileFailure(error))
        }
        live.webUpdated(project: project, url: result.url, scripts: result.scripts)
        live.pages.publish(.structure, at: folder)
        return sitemapReturn(form.page, form.sheet)
    }

    app.post("api", "web-rename", "**") { req async throws -> WebRenameResult in
        struct Rename: Content { let reference: String; let name: String }
        let identity = try session(req, store: store)
        let user = identity.user
        guard user != nil || req.hasSession else { throw Abort(.unauthorized) }
        try verify(req, token: req.headers.first(name: "X-CSRF-Token"))
        let path = try await store.sheetPath(req)
        let body = try req.content.decode(Rename.self)
        let result = try await req.application.threadPool.runIfActive { () throws -> WebRenameResult in
            let usages = store.webUsage(body.reference, project: path.parts[0])
            let renamed = try store.renameWeb(body.reference, to: body.name, in: path, user: user, unlocks: identity.unlocks)
            // A többi lap linkjei is az új nevet kapják (a saját lapot a kliens frissíti); a kimaradt lapokat a kliens jelzi.
            return WebRenameResult(reference: renamed, failed: relinkWeb(usages, to: renamed, skipping: path.url, user: user, unlocks: identity.unlocks))
        }
        live.pages.publish(.structure, at: try WorksheetPath([path.parts[0]]))
        return result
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

    // A fájl neve vagy publikus joga változott (editor.js renameFile, toggleFilePublic): a fájlt használó többi lap dobozai
    // frissülnek (az ott nyitott szerkesztő azonnal látja). `name`: a fájl azonosítója a tulajdonos lapon, `from`: a kérő lapja.
    app.post("api", "file-touch", "**") { req async throws -> HTTPStatus in
        let identity = try session(req, store: store)
        guard identity.user != nil || req.hasSession else { throw Abort(.unauthorized) }
        try verify(req, token: req.headers.first(name: "X-CSRF-Token"))
        let path = try await store.sheetPath(req)
        guard let name = req.query[String.self, at: "name"], let from = req.query[String.self, at: "from"] else { throw Abort(.badRequest) }
        await touchFileUsers(req, asset: name, owner: path, except: from, user: identity.user, unlocks: identity.unlocks)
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
            var released: [ReleasedSheet] = []
            for usage in try store.usage(of: body.id, in: path, user: user, unlocks: identity.unlocks) where usage.sheet != path.url {
                do {
                    let sheet = try store.sheetPath(url: usage.sheet)
                    var board = try store.load(sheet, user: user, unlocks: identity.unlocks)
                    let ids = Set(usage.nodes)
                    // Az eredeti dobozok (és törlésnél a velük eltűnő vonalak): visszaállításkor visszakerülnek.
                    let record = ReleasedSheet(sheet: usage.sheet, mode: body.mode, nodes: board.nodes.filter { ids.contains($0.id) },
                        edges: body.mode == "delete" ? board.edges.filter { ids.contains($0.source ?? "") || ids.contains($0.target.node ?? "") } : [])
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
                    if !record.nodes.isEmpty { released.append(record) }
                } catch { failed.append(usage.title) }
            }
            try store.trashTarget(of: body.id, in: path, user: user, unlocks: identity.unlocks, released: released)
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
        let web = try await req.application.threadPool.runIfActive { () throws -> (url: String, scripts: String?)? in
            switch body.action {
            case "restore":
                guard let path = body.path else { throw Abort(.badRequest) }
                return try store.restoreTrash(projectPath.parts[0], path: path, user: identity.user, unlocks: identity.unlocks)
            case "empty":
                try store.emptyTrash(projectPath.parts[0], user: identity.user, unlocks: identity.unlocks)
                return nil
            default: throw Abort(.badRequest)
            }
        }
        // .web-be visszaállított elem: a nyitott szerkesztők élő ablaka újratölt (mint a .web oldaltérképes műveleteinél).
        if let web { live.webUpdated(project: projectPath.parts[0], url: web.url, scripts: web.scripts) }
        live.pages.publish(.structure, at: projectPath)
        return .noContent
    }

    // A projekt lomtára űrlappal (az oldaltérkép Lomtár panelje, szkript nélkül is): visszaállítás (`restore`, alapértelmezett)
    // vagy végleges törlés (`purge`, kezelési joggal); utána vissza az oldaltérképre.
    app.post("api", "trash-form", ":project") { req async throws -> Response in
        struct Form: Content { var path: String; var action: String?; var sheet: String?; var csrf: String }
        let identity = try session(req, store: store)
        let form = try req.content.decode(Form.self)
        try verify(req, token: form.csrf)
        let projectPath = try WorksheetPath([req.parameters.get("project") ?? ""])
        let back = mapAddress(projectPath.folderURL, page: form.sheet)
        do {
            let web = try await req.application.threadPool.runIfActive { () throws -> (url: String, scripts: String?)? in
                if form.action == "purge" { try store.purgeTrash(projectPath.parts[0], path: form.path, user: identity.user, unlocks: identity.unlocks); return nil }
                return try store.restoreTrash(projectPath.parts[0], path: form.path, user: identity.user, unlocks: identity.unlocks)
            }
            if let web { live.webUpdated(project: projectPath.parts[0], url: web.url, scripts: web.scripts) }
        } catch let error as any AbortError where error.status != .internalServerError {
            return redirect(back + "&bin&err=bin#sitemap-trash")
        }
        live.pages.publish(.structure, at: projectPath)
        return redirect(back + "#sitemap-trash")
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
            let asset = try store.storeAttachment(bytes, named: name, at: path, user: user, unlocks: identity.unlocks)
            // Kép: a vászon méretszintjei a háttérben készülnek el (DisplayImage.swift), a szerkesztő első kérése már azokat kapja.
            if DisplayImage.sourceTypes.contains((asset as NSString).pathExtension.lowercased()),
               let stored = try? store.contents(path, user: user, unlocks: identity.unlocks, named: asset).first {
                store.prepareDisplayImages(for: stored)
            }
            return asset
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
        // A szerkesztő a saját lapján maga lépteti a doboz változatszámát (`from`); a fájlt használó többi lap itt.
        if let from = req.query[String.self, at: "from"] {
            await touchFileUsers(req, asset: name, owner: path, except: from, user: user, unlocks: identity.unlocks)
        }
        live.pages.publish(.attachments, at: path)
        return .noContent
    }

    // Szövegfájl tartalma változott: a fájlt használó többi lap dobozainak `file.rev` számlálója nő, így az ott nyitott
    // szerkesztők újratöltik (és a struktúra-konténer a forrásból újragenerálódik, editor.js structureLeader). Ha egy
    // dobozt más fog, az a lap a következő betöltéskor frissül (2026-12-07).
    @Sendable func touchFileUsers(_ req: Request, asset: String, owner: WorksheetPath, except: String, user: User?, unlocks: Set<String>) async {
        _ = try? await req.application.threadPool.runIfActive { () -> Void in
            let skip = Set([except, (try? store.sheetPath(url: except))?.url].compactMap { $0 })
            for usage in store.fileUsage(asset: asset, at: owner) where !skip.contains(usage.sheet) {
                guard let sheet = try? store.sheetPath(url: usage.sheet),
                      var board = try? store.load(sheet, user: user, unlocks: unlocks) else { continue }
                let ids = Set(usage.nodes)
                for index in board.nodes.indices where ids.contains(board.nodes[index].id) {
                    let rev = board.nodes[index].file?.rev ?? 0
                    board.nodes[index].file?.rev = rev + 1
                }
                _ = try? live.update(sheet, sheet: board, user: user, client: nil, unlocks: unlocks, ownSelections: true)
            }
        }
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
                  board.nodes[index].isTextFile, board.nodes[index].type != "table", board.nodes[index].type != "xlsx", !file.isCommon,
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
        if let owner = try? await req.application.threadPool.runIfActive({ () throws -> (String, WorksheetPath)? in
            let board = try store.load(path, user: user, unlocks: identity.unlocks)
            guard let file = board.nodes.first(where: { $0.id == id })?.file, let owner = file.sheet(from: path) else { return nil }
            return (file.asset, owner)
        }) {
            await touchFileUsers(req, asset: owner.0, owner: owner.1, except: path.url, user: user, unlocks: identity.unlocks)
        }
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
        let response = try await req.streamFile(file)
        response.headers.replaceOrAdd(name: .contentType, value: "image/jpeg")
        response.headers.replaceOrAdd(name: "X-Content-Type-Options", value: "nosniff")
        response.headers.replaceOrAdd(name: .cacheControl, value: "private, max-age=86400")
        return response
    }

    // .web doboz pillanatképe (5.7): a lap mappájában tárolt kép dobozonként. `id`: a doboz; `anchors=1`: a horgony-helyek.
    app.get("api", "web-snapshot", "**") { req async throws -> Response in
        let identity = try session(req, store: store)
        let path = try await store.sheetPath(req)
        let id = req.query[String.self, at: "id"] ?? ""
        let kind = WorksheetStore.WebPicture(rawValue: req.query[String.self, at: "kind"] ?? "") ?? .shot
        // Kép mód: a kép mérete és a köthető elemek helye egyben.
        if req.query[String.self, at: "anchors"] == "1", kind == .plain {
            let companion = try await req.application.threadPool.runIfActive { try store.webSnapshotCompanion(path, node: id, user: identity.user, unlocks: identity.unlocks, kind: .plain) }
            let result = response(String(decoding: try JSONEncoder().encode(companion), as: UTF8.self), type: "application/json")
            result.headers.replaceOrAdd(name: .cacheControl, value: "no-store")
            return result
        }
        if req.query[String.self, at: "anchors"] == "1" {
            // `size=1`: a kép méretével együtt (a szerkesztő ebből látja, ha a dobozt a kép készülte óta átméretezték).
            let body: Data
            if req.query[String.self, at: "size"] == "1" {
                body = try JSONEncoder().encode(try await req.application.threadPool.runIfActive { try store.webSnapshotCompanion(path, node: id, user: identity.user, unlocks: identity.unlocks) })
            } else {
                body = try JSONEncoder().encode(try await req.application.threadPool.runIfActive { try store.webSnapshotAnchors(path, node: id, user: identity.user, unlocks: identity.unlocks) })
            }
            let result = response(String(decoding: body, as: UTF8.self), type: "application/json")
            result.headers.replaceOrAdd(name: .cacheControl, value: "no-store")
            return result
        }
        let part = req.query[Int.self, at: "part"] ?? 0
        var (file, type) = try await req.application.threadPool.runIfActive { try store.webSnapshot(path, node: id, user: identity.user, unlocks: identity.unlocks, kind: kind, part: part) }
        // `half=1` (passzív kép szelete): fél szélességű WebP-másolat a `.slices` mappában (`<alap>-<n>.half.webp`; a
        // kép törlésekor a szeletekkel együtt törlődik). Ha nem készíthető el, a teljes szelet megy.
        if kind == .plain, req.query[String.self, at: "half"] == "1" {
            let source = file
            let half: URL? = try await req.application.threadPool.runIfActive {
                let manager = FileManager.default
                let folder = part == 0 ? source.deletingLastPathComponent().appendingPathComponent(WorksheetStore.webSliceFolder, isDirectory: true) : source.deletingLastPathComponent()
                let target = folder.appendingPathComponent(source.deletingPathExtension().lastPathComponent + (part == 0 ? "-0" : "") + ".half.webp")
                let date: (URL) -> Date? = { (try? manager.attributesOfItem(atPath: $0.path))?[.modificationDate] as? Date }
                if let made = date(target), let from = date(source), from <= made { return target }
                guard let size = WebScreenshot.pixelSize(source), size.width >= 2 else { return nil }
                try? manager.createDirectory(at: folder, withIntermediateDirectories: true)
                return PreviewRaster.shrink(source: source, to: target, width: max(1, Int(size.width) / 2)) ? target : nil
            }
            if let half { file = half; type = "image/webp" }
        }
        let result = try await req.streamFile(file)
        result.headers.replaceOrAdd(name: .contentType, value: type)
        result.headers.replaceOrAdd(name: "X-Content-Type-Options", value: "nosniff")
        // A cím a változattal (`v`) egyedi; változat nélkül mindig friss.
        result.headers.replaceOrAdd(name: .cacheControl, value: req.query[String.self, at: "v"] == nil ? "no-store" : "private, max-age=86400")
        return result
    }
    app.on(.PUT, "api", "web-snapshot", "**", body: .collect(maxSize: "32mb")) { req async throws -> [String: String] in
        try verify(req, token: req.headers.first(name: "X-CSRF-Token"))
        let identity = try session(req, store: store)
        let path = try await store.sheetPath(req)
        guard let id = req.query[String.self, at: "id"], let buffer = req.body.data, buffer.readableBytes > 0 else { throw Abort(.badRequest) }
        let image = Data(buffer.readableBytesView), anchors = uploadedAnchors(req), kind = WorksheetStore.WebPicture(rawValue: req.query[String.self, at: "kind"] ?? "") ?? .shot
        // Passzív kép szeletei: `part` (0: fő kép), a fő képpel a szeletek magassága (`X-ThinkNodes-Tiles`: "4096,4096,1200").
        let part = req.query[Int.self, at: "part"] ?? 0
        let tiles = (req.headers.first(name: "X-ThinkNodes-Tiles") ?? "").split(separator: ",").prefix(64).compactMap { Int($0) }
        let columns = (req.headers.first(name: "X-ThinkNodes-Columns") ?? "").split(separator: ",").prefix(64).compactMap { Int($0) }
        let span = Double(req.headers.first(name: "X-ThinkNodes-Span") ?? "") ?? 1
        let version = try await req.application.threadPool.runIfActive {
            try store.storeWebSnapshot(path, node: id, image: image, anchors: anchors, user: identity.user, unlocks: identity.unlocks, kind: kind, part: part, tiles: tiles, columns: columns, span: span)
        }
        return ["version": version]
    }
    // Szerveres kép egy .web dobozról (docs/szerver-raszter-plan.md): a szerveren futó fej nélküli Chrome készíti, és a
    // kliens feltöltése helyett ugyanúgy tárolódik (`storeWebSnapshot`). Hiba (503): `{code, reason}` – a szerkesztő ilyenkor
    // a kliens oldali módszerre vált, és kiírja az okot.
    // A projekt képsora a szerkesztő „Rendering…” feliratához (a képkérés a kész képig vár; közben ez mutatja, hogy a
    // kép sorban áll-e): `waiting` – még nem indult el (minden folyamathely foglalt), `queued` – ennyi kép vár.
    app.get("api", "web-render-queue", "**") { req async throws -> [String: Int] in
        let identity = try session(req, store: store)
        guard identity.user != nil else { throw Abort(.unauthorized) }
        let path = try await store.sheetPath(req)
        guard let project = path.parts.first else { throw Abort(.badRequest) }
        _ = try await req.application.threadPool.runIfActive { try store.open(path, user: identity.user, unlocks: identity.unlocks) }
        let state = ServerRaster.shared.queue(project: project)
        return ["queued": state.queued, "running": state.running ? 1 : 0, "waiting": state.waitingForSlot ? 1 : 0]
    }

    app.post("api", "web-render", "**") { req async throws -> Response in
        struct Body: Content {
            var id: String; var kind: String; var page: String?; var scroll: [Double]?
            var width: Double; var height: Double; var boxWidth: Double; var boxHeight: Double; var anchors: [String]?
        }
        try verify(req, token: req.headers.first(name: "X-CSRF-Token"))
        let identity = try session(req, store: store)
        guard let user = identity.user else { throw Abort(.unauthorized) }
        let path = try await store.sheetPath(req)
        let body = try req.content.decode(Body.self)
        guard let kind = RasterKind(rawValue: body.kind), [body.width, body.height, body.boxWidth, body.boxHeight].allSatisfy({ $0.isFinite && $0 > 0 }) else {
            throw Abort(.badRequest)
        }
        func failed(_ failure: RasterFailure) throws -> Response {
            let result = Response(status: .serviceUnavailable, body: .init(data: try JSONEncoder().encode(failure)))
            result.headers.contentType = .json
            return result
        }
        guard let project = path.parts.first else { throw Abort(.badRequest) }
        let state = store.serverRaster(project: project)
        guard state.site else { return try failed(RasterFailure("off", "a szerveres raszterezés ki van kapcsolva")) }
        guard state.project else { return try failed(RasterFailure("project", "a projektben nincs engedélyezve a szerveres raszterezés")) }
        guard let origin = ServerRaster.shared.origin else { return try failed(.missing) }
        // A doboz és a .web címe a lapból; szerkesztési jog nélkül a kép nem készül el (a tárolás is ellenőrzi).
        let reference: WebPresentationReference = try await req.application.threadPool.runIfActive {
            let sheet = try store.open(path, user: user, unlocks: identity.unlocks)
            guard try store.access(path, sheet: sheet, user: user, unlocks: identity.unlocks).editable else { throw Abort(.forbidden) }
            guard let node = sheet.nodes.first(where: { $0.id == body.id }), let reference = node.link?.webReference else { throw Abort(.notFound) }
            return reference
        }
        // Külső forrásos (jóváhagyott) oldal: a szerver renderelője nem éri el a külső címeket, a böngésző készíti a képet.
        if store.webNeedsNetwork(project: project, reference: reference) { return try failed(.network) }
        let page = body.page ?? ""
        guard page.count <= 2048, !page.hasPrefix("/"), !page.contains(".."), !page.contains("://"), !page.contains("\\") else { throw Abort(.badRequest) }
        let address = origin.scheme + "://" + origin.host + ":" + String(origin.port) + reference.url(in: project) + page
        let scroll = body.scroll.flatMap { $0.count == 2 ? $0.map { min(100_000, max(0, $0.isFinite ? $0 : 0)) } : nil } ?? [0, 0]
        let job = RasterJob(project: project, url: address, kind: kind, width: min(body.width, 16_000), height: min(body.height, 16_000),
                            boxWidth: body.boxWidth, boxHeight: body.boxHeight, scroll: scroll,
                            anchors: (body.anchors ?? []).filter { $0.count <= 256 }.prefix(64).map { $0 })
        let image: RasterImage
        do { image = try await ServerRaster.shared.render(job, user: user, unlocks: identity.unlocks) }
        catch let failure as RasterFailure { return try failed(failure) }
        let pictureKind: WorksheetStore.WebPicture = kind == .plain ? .plain : .shot
        // A vonalak horgonyai elöl: a korlát (passzív kép 400, pillanatkép 64) a többi elemhelyet vágja le.
        let limit = kind == .plain ? 400 : 64
        let valid = WebScreenshot.Companion.cleaned(image.anchors, limit: Int.max)
        let first = job.anchors.filter { valid[$0] != nil }, rest = valid.keys.filter { !job.anchors.contains($0) }.sorted()
        let anchors = Dictionary(uniqueKeysWithValues: (first + rest).prefix(limit).map { ($0, valid[$0]!) })
        let version = try await req.application.threadPool.runIfActive { () -> String in
            let version = try store.storeWebSnapshot(path, node: body.id, image: image.parts[0], anchors: anchors, user: user, unlocks: identity.unlocks,
                                                     kind: pictureKind, part: 0, tiles: image.rows, columns: image.columns, span: image.span, server: true)
            for (index, part) in image.parts.enumerated().dropFirst() {
                _ = try store.storeWebSnapshot(path, node: body.id, image: part, anchors: [:], user: user, unlocks: identity.unlocks, kind: pictureKind, part: index)
            }
            return version
        }
        struct Made: Content { var version: String; var anchors: [String: [Double]]; var width: Int; var height: Int; var rows: [Int]; var columns: [Int]; var span: Double }
        let result = Response(status: .ok, body: .init(data: try JSONEncoder().encode(Made(version: version, anchors: anchors, width: image.width, height: image.height,
                                                                                            rows: image.rows, columns: image.columns, span: image.span))))
        result.headers.contentType = .json
        return result
    }
    app.delete("api", "web-snapshot", "**") { req async throws -> HTTPStatus in
        try verify(req, token: req.headers.first(name: "X-CSRF-Token"))
        let identity = try session(req, store: store)
        let path = try await store.sheetPath(req)
        let id = req.query[String.self, at: "id"] ?? ""
        let kind = WorksheetStore.WebPicture(rawValue: req.query[String.self, at: "kind"] ?? "") ?? .shot
        try await req.application.threadPool.runIfActive { try store.removeWebSnapshot(path, node: id, user: identity.user, unlocks: identity.unlocks, kind: kind) }
        return .noContent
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
            response = try await req.streamFile(file)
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

    // A felhasználó által olvasható projektek (a fájlböngésző „Más projekt” választója): név (útvonal) és cím.
    app.get("api", "projects") { req async throws -> [[String: String]] in
        let identity = try session(req, store: store)
        return try await req.application.threadPool.runIfActive {
            var result: [[String: String]] = []
            for item in try store.list(user: identity.user, rootsOnly: true, unlocks: identity.unlocks) {
                guard try store.access(item.path, sheet: item.worksheet, user: identity.user, unlocks: identity.unlocks).readable else { continue }
                let name = item.path.parts[0]
                result.append(["name": name, "title": store.folderTitles([name]).first ?? item.worksheet.title])
            }
            for item in store.sheetlessProjects(user: identity.user, unlocks: identity.unlocks) where item.access.readable {
                let name = item.path.parts[0]
                result.append(["name": name, "title": store.folderTitles([name]).first ?? name])
            }
            return result.sorted { ($0["title"] ?? "").localizedStandardCompare($1["title"] ?? "") == .orderedAscending }
        }
    }

    app.get("api", "browse", "**") { req async throws -> BrowseListing in
        let identity = try session(req, store: store)
        let path = try await store.sheetPath(req)
        return try await req.application.threadPool.runIfActive {
            // `sheet`: a böngészőt nyitó lap (a saját előfordulását a kliens számolja élőben).
            let sheet = req.query[String.self, at: "sheet"].flatMap { try? store.sheetPath(url: $0) }
            return try store.browse(path, user: identity.user, unlocks: identity.unlocks, except: sheet, counts: true)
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
        // `sheets=1`: Excel-munkafüzet munkalapjainak listája ({"sheets": [{name, rows, cols}]}; a csak nézhető dobozokhoz).
        if req.query[String.self, at: "sheets"] == "1" {
            guard file.pathExtension.lowercased() == "xlsx" else { throw Abort(.badRequest) }
            let source = file
            let sheets = try await req.application.threadPool.runIfActive { try TableFiles.workbookSheets(source) }
            let list = sheets.map { ["name": $0.name, "rows": $0.rows, "cols": $0.cols] as [String: Any] }
            let json = try JSONSerialization.data(withJSONObject: ["sheets": list], options: [.sortedKeys])
            let result = Response(status: .ok, body: .init(data: json))
            result.headers.replaceOrAdd(name: .contentType, value: "application/json; charset=utf-8")
            result.headers.replaceOrAdd(name: .cacheControl, value: "no-store")
            return result
        }
        // `table=<munkalap>`: Excel-munkafüzet (csak nézhető `xlsx` doboz) munkalapja táblázat-JSON-ként (0-tól számolva).
        if let index = req.query[Int.self, at: "table"] {
            guard file.pathExtension.lowercased() == "xlsx", index >= 0 else { throw Abort(.badRequest) }
            let source = file
            guard let json = try await req.application.threadPool.runIfActive({ try TableFiles.sheetJSON(source, sheet: index) }) else {
                throw Abort(.notFound, reason: "A munkafüzetben nincs ilyen munkalap.")
            }
            let result = Response(status: .ok, body: .init(data: json))
            result.headers.replaceOrAdd(name: .contentType, value: "application/json; charset=utf-8")
            result.headers.replaceOrAdd(name: "X-Content-Type-Options", value: "nosniff")
            result.headers.replaceOrAdd(name: .cacheControl, value: "no-store")
            return result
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
        // `display=<képpont>` (a szerkesztő vászna kéri a képdobozokhoz, a doboz képernyőn látható mérete szerint): a kép
        // előre elkészített, kisebb méretszintje (64 … 4096, a legkisebb, amely legalább ekkora); `display=1`: a teljes
        // méret (progresszív JPEG helyett a veszteségmentes alap JPEG). DisplayImage.swift, docs/kepvaltozatok-plan.md – Safari
        // a vászon képeit minden újrafestésnél újra kibontja, a teljes felbontásban. Ha a kép még nincs előkészítve, az
        // eredeti megy (a kérés nem vár), az előkészítés háttérsorba áll.
        // `display=size`: az eredeti kép képpontmérete (a szerkesztő „Eredeti méret / arány” gombjához – a vásznon a kisebb
        // szint látszik, annak mérete nem az eredetié).
        if req.query[String.self, at: "display"] == "size" {
            let source = file
            guard let size = try await req.application.threadPool.runIfActive({ DisplayImage.header(source) }) else { throw Abort(.unsupportedMediaType) }
            let result = response("{\"width\":\(size.width),\"height\":\(size.height)}", type: "application/json")
            result.headers.replaceOrAdd(name: .cacheControl, value: "no-store")
            return result
        }
        var served = file
        if let display = req.query[String.self, at: "display"], !display.isEmpty {
            let wanted = display == "1" ? nil : Int(display).map { min(max($0, 1), 100_000) }
            let source = file
            if display == "1" || wanted != nil,
               let variant = try await req.application.threadPool.runIfActive({ store.displayImage(for: source, wanted: wanted) }) { served = variant }
        }
        let result = try await req.streamFile(served)
        result.headers.replaceOrAdd(name: .contentDisposition, value: "attachment; filename*=UTF-8''" + encodeQuery(file.lastPathComponent))
        result.headers.replaceOrAdd(name: .contentType, value: "application/octet-stream")
        if req.query[String.self, at: "inline"] == "1", let mime = canvasAssetType(name) {
            // A változat típusa a ténylegesen küldött fájlé (PNG-ből JPEG-szint is lehet).
            let sent = served == file ? mime : served.pathExtension == "png" ? "image/png" : "image/jpeg"
            result.headers.replaceOrAdd(name: .contentType, value: sent)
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
            let result = try await req.streamFile(url)
            result.headers.replaceOrAdd(name: .contentDisposition, value: "attachment; filename*=UTF-8''" + encodeQuery(url.lastPathComponent))
            result.headers.replaceOrAdd(name: .contentType, value: "application/octet-stream")
            result.headers.replaceOrAdd(name: "X-Content-Type-Options", value: "nosniff")
            result.headers.replaceOrAdd(name: .cacheControl, value: "no-store")
            return result
        }
    }

    /// A mappa címe (docs/url-plan.md): a nézetet a query dönti el – `log` > `file` > `map` > szerkesztő (query nélkül);
    /// a lapot a `page` (a mappához viszonyítva: `lap` vagy `almappa/lap`), hiányában a mappa főlapja.
    @Sendable func folderView(_ req: Request, folder: WorksheetPath, identity: SessionInfo) async throws -> Response {
        let keys = queryKeys(req)
        // A napló és a fájllista projektszintű: almappa címén is a projekté.
        if keys.contains("log") { return try await track.logPage(req, project: folder.parts[0], identity: identity) }
        if keys.contains("file") { return try await filesResponse(req, project: folder.parts[0], identity: identity) }
        if keys.contains("chat") { return try await chatPageResponse(req, project: folder.parts[0], identity: identity) }
        let selected: WorksheetPath?
        if let page = req.query[String.self, at: "page"]?.split(separator: "/").map({ String($0).precomposedStringWithCanonicalMapping }),
           !page.isEmpty {
            let target = folder.parts + page
            switch try await req.application.threadPool.runIfActive({ store.locate(target) }) {
            case .sheet(let sheet) where sheet.parts != target:
                selected = sheet
            // A `page` egy mappát nevez meg: a mappa címe (a többi kulcs marad).
            case .sheet(let sheet):
                return redirect(sheet.folderAddress + query(req, removing: ["page"]))
            case .folder(let sub):
                return redirect(sub.folderAddress + query(req, removing: ["page"]))
            case .file, .none:
                return missingPage(identity, updates: live.pages.subscribe(.index))
            }
        } else {
            selected = nil
        }
        @Sendable func sitemap() async throws -> Response {
            // Szkript nélküli néző is jelenlévő (a Felhasználók szekcióban 45 mp-ig): a lap letöltése jelentkezés. A szkriptes
            // jelentkezés (sitemap.js) ugyanazzal a munkamenettel ezt kiváltja (Collaboration.visit).
            if let session = req.cookies[req.application.sessions.configuration.cookieName]?.string, folder.parts.count >= 1,
               store.projectReadable(folder.parts[0], user: identity.user, unlocks: identity.unlocks) {
                let settings = try? store.settings(), name = identity.user?.name
                live.visit(project: folder.parts[0], client: Collaboration.pageClient(session), user: identity.user,
                           color: name.flatMap { settings?.color(for: $0) } ?? "#888888", avatar: name.flatMap { settings?.preferences?[$0]?.avatar } ?? 1,
                           leaving: false, folder: folder.parts.dropFirst().joined(separator: "/"), session: session)
            }
            return try await sitemapResponse(req, folder: folder, selected: selected, identity: identity, store: store, track: track.track,
                                      updates: live.pages.subscribe(.viewer(folder.folderURL + "/~")), pages: live.pages,
                                      people: { live.projectPeople($0) })
        }
        if keys.contains("map") { return try await sitemap() }
        if let selected {
            // A szerkesztőben a lap saját mappája a kanonikus cím: `/projekt/?page=sub/lap` → `/projekt/sub/?page=lap`.
            guard selected.parts == folder.parts else {
                return redirect(selected.folderAddress + query(req, removing: ["page"], adding: selected.pageValue.map { [("page", $0)] } ?? []))
            }
            return try await editorResponse(req, path: selected, identity: identity)
        }
        // Query nélkül a mappa főlapja; ha nincs (lap nélküli mappa) vagy nem olvasható, az oldaltérkép ugyanezen a címen.
        let main = try await req.application.threadPool.runIfActive { try store.sheetPath(folder.parts) }
        guard main.sheet != nil else { return try await sitemap() }
        return try await editorResponse(req, path: main, identity: identity, fallback: sitemap)
    }

    /// Minden más cím (docs/url-plan.md): `.web` oldal, a mappa egy fájlja, vagy egy mappa (perjellel a végén). A lap neve
    /// az útvonalban nem cím: a lapot a `?page=` jelöli.
    @Sendable func worksheetOrPresentation(_ req: Request) async throws -> Response {
        let identity = try session(req, store: store)
        let candidates = try WebPresentationRequest.candidates(req.url.path)
        if !candidates.isEmpty, let result = try await serveWebPresentation(req, candidates: candidates, identity: identity, store: store, webSessions: webSessions) {
            return result
        }
        let raw = req.url.path.split(separator: "/").map { $0.removingPercentEncoding ?? String($0) }
        guard let location = try await req.application.threadPool.runIfActive({ store.locate(raw) }) else {
            if ["api", "export"].contains(raw.first?.lowercased() ?? "") { throw Abort(.notFound) }
            return missingPage(identity, updates: live.pages.subscribe(.index))
        }
        let folder: WorksheetPath
        switch location {
        case .file(let parent, let name):
            return try await folderFileResponse(req, folder: parent, name: name, identity: identity, store: store)
        case .folder(let found):
            folder = found
        case .sheet(let sheet):
            // Csak a mappa címe érvényes (a tároló a főlapjára oldja fel); a `mappa/lapnév` alak nem.
            guard raw.map(\.precomposedStringWithCanonicalMapping) == sheet.parts else {
                return missingPage(identity, updates: live.pages.subscribe(.index))
            }
            folder = sheet.folderMain
        }
        // A mappa címe perjellel végződik.
        guard req.url.path.hasSuffix("/") else { return permanentRedirect(folder.folderAddress + query(req, removing: [])) }
        return try await folderView(req, folder: folder, identity: identity)
    }
    // A .web oldalak (`/projekt/mappa/név.web/...`) is ide futnak be: a cím a lemezen lévő útvonal.
    app.get("**", use: worksheetOrPresentation)

    // Utolsóként regisztrálva: a leállás első lépése (RestartNotice).
    application.lifecycle.use(RestartNotice(live: live))
}

/// Értelmezhetetlen cím (pl. kódolatlan `{`, `"` a lekérdezésben: `/projekt/?page=lap&tnPerf={"grid":"none"}`): a Vapor ilyenkor
/// üres címet kap, és a főoldalt adná 200-zal. Helyette 400 és egy rövid hibaoldal (a kódolt cím működik).
/// Saját lap nem kerülhet iframe-be: minden válasz, amely maga nem szabja meg a beágyazást (`frame-ancestors`), kap egy
/// `frame-ancestors 'none'` CSP-t (a meglévő CSP mellé, külön fejlécként – mindkettő érvényes). Csak a .web oldal
/// ágyazható be (a saját originből, WebPresentation.swift). Az élő .web iframe `allow-same-origin`-t kap (Safari-hiba
/// megkerülése, docs/web-plan.md): ha az oldal saját lapra navigálna, az nem töltődhet be a szerkesztő originjével.
private struct FrameGuardMiddleware: AsyncMiddleware {
    func respond(to request: Request, chainingTo next: any AsyncResponder) async throws -> Response {
        let response = try await next.respond(to: request)
        if !response.headers["Content-Security-Policy"].contains(where: { $0.contains("frame-ancestors") }) {
            response.headers.add(name: "Content-Security-Policy", value: "frame-ancestors 'none'")
        }
        return response
    }
}

/// A bejelentkezett kérések ideje felhasználónként (csak memóriában): az admin „Jelenlévők” szakaszának „Projekten
/// kívül” sorához (docs/google-avatar-plan.md, 10. pont).
private struct ActivityMiddleware: AsyncMiddleware {
    let live: Collaboration
    func respond(to request: Request, chainingTo next: any AsyncResponder) async throws -> Response {
        if request.hasSession, let name = request.session.data["user"] { live.noteActivity(name) }
        return try await next.respond(to: request)
    }
}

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
    let directory: String
    let compression: StaticCompression

    init(directory: String, compression: StaticCompression) {
        files = FileMiddleware(publicDirectory: directory, cachePolicy: .noCache)
        self.directory = directory.hasSuffix("/") ? directory : directory + "/"
        self.compression = compression
    }

    func respond(to request: Request, chainingTo next: any AsyncResponder) async throws -> Response {
        let path = request.url.path
        let decoded = path.removingPercentEncoding ?? path
        if WebPresentationRequest.matches(path) || WebPresentationRequest.matches(decoded) ||
            decoded.split(separator: "/").contains(where: { $0.hasSuffix(".web") }) {
            return try await next.respond(to: request)
        }
        let response = try await files.respond(to: request, chainingTo: next)
        // A kiszolgált statikus fájl előre tömörített alakja (StaticCompression); a 304-es és a részleges válasz marad.
        guard request.method == .GET, response.status == .ok, request.headers.first(name: .range) == nil,
              response.headers.first(name: .eTag) != nil, response.headers.first(name: .contentEncoding) == nil,
              let encoding = compression.preferred(request.headers[.acceptEncoding].joined(separator: ",")),
              !decoded.split(separator: "/").contains(where: { $0 == ".." || $0.hasPrefix(".") }) else { return response }
        let relative = decoded.hasPrefix("/") ? String(decoded.dropFirst()) : decoded
        guard let data = compression.data(directory + relative, encoding: encoding) else { return response }
        response.body = .init(data: data)
        response.headers.replaceOrAdd(name: .contentEncoding, value: encoding.rawValue)
        response.headers.replaceOrAdd(name: .contentLength, value: String(data.count))
        response.headers.replaceOrAdd(name: .vary, value: "Accept-Encoding")
        response.headers.responseCompression = .disable
        return response
    }
}

/// A feltöltött kép kísérő horgonyai az `X-ThinkNodes-Anchors` fejlécből (URL-kódolt JSON: választó → [x, y, sz, m]).
func uploadedAnchors(_ req: Request) -> [String: [Double]] {
    guard let header = req.headers.first(name: "X-ThinkNodes-Anchors"), header.utf8.count <= 60_000,
          let text = header.removingPercentEncoding,
          let anchors = try? JSONDecoder().decode([String: [Double]].self, from: Data(text.utf8)) else { return [:] }
    return anchors
}

private func serveWebPresentation(_ req: Request, candidates: [WebPresentationRequest], identity: SessionInfo, store: WorksheetStore,
                                  webSessions: WebPresentationSessions) async throws -> Response? {
    let sessions = req.application.sessions
    // A szerveres renderelő (ServerRaster.swift) kérései: süti nincs, a jel a képet kérő felhasználó jogát hordozza,
    // csak a jel projektjén belül és a kép idejére. Érvénytelen jel: névtelen kérés.
    let renderToken = req.headers.first(name: ServerRaster.tokenHeader)
    for candidate in candidates {
        do {
            let viewer: SessionInfo
            if let renderToken {
                guard let grant = ServerRaster.shared.grant(renderToken, scope: candidate.scope) else { throw Abort(.notFound) }
                viewer = SessionInfo(user: grant.user, unlocks: grant.unlocks)
            } else if let lease = candidate.lease {
                guard let session = webSessions.session(lease: lease, scope: candidate.scope,
                    cookie: req.cookies[WebPresentationSessions.cookieName]?.string,
                    cookieless: req.headers.first(name: .origin) == "null" && WebPresentationSessions.cookieless(candidate)),
                    let data = try await sessions.driver.readSession(session, for: req).get() else { throw WebLeaseExpired() }
                let user = try authenticatedUser(data, store: store)
                if data["user"] != nil && user == nil { throw Abort(.notFound) }
                viewer = SessionInfo(user: user, unlocks: documentUnlocks(data))
            } else {
                viewer = identity
            }
            // Az oldal változata a kliensnek: ezzel jegyzi meg, mihez készített már saját előnézetet (a képet a kliens
            // készíti és a böngészőben tartja – a szerver nem tárol kliens készítette előnézetet).
            if candidate.asset == ["_tn-preview"], req.query[String.self, at: "state"] == "1" {
                guard let page = try await req.application.threadPool.runIfActive({
                    try store.webPageVersion(candidate, user: viewer.user, unlocks: viewer.unlocks)
                }) else { continue }
                let result = response(String(decoding: try JSONEncoder().encode(["page": page]), as: UTF8.self), type: "application/json")
                result.headers.replaceOrAdd(name: .cacheControl, value: "no-store")
                return result
            }
            guard let (asset, directory, publicRead, scripts) = try await req.application.threadPool.runIfActive({
                try store.webAsset(candidate, user: viewer.user, unlocks: viewer.unlocks)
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
                      <text x="160" y="150" fill="#c9d6e3" text-anchor="middle" font-family="sans-serif" font-size="16">\(name)</text>
                      <text x="160" y="172" fill="#8aa0b6" text-anchor="middle" font-family="sans-serif" font-size="13">Élő weboldal – nincs elérhető előnézet</text>
                    </svg>
                    """, type: "image/svg+xml")
            }
            let query = req.url.query.map { "?" + $0 } ?? ""
            if directory && !candidate.trailingSlash { return redirect(candidate.url + "/" + query) }
            if asset.isHTML, candidate.mirrored { return redirect(candidate.url + query) }
            guard asset.isHTML else { return try await asset.response(to: req, readable: candidate.outside == nil) }
            // Minden HTML oldal tükrözött <base>-t kap, hogy a `../` hivatkozás a projektmappán belül feloldható legyen.
            // Bérlet akkor kell, ha a homokozó (cookie nélkül) magától nem olvashatná: zárt .web, vagy bejelentkezett néző
            // (a projekt többi fájljához). Egyébként a publikus jelölő elég.
            let folders = directory ? candidate.asset : Array(candidate.asset.dropLast())
            let allowed = scripts?.allowed ?? []
            guard renderToken == nil, !publicRead || identity.user != nil, let cookie = req.cookies[sessions.configuration.cookieName] else {
                return try await asset.response(to: req, baseURL: candidate.baseURL(nil, folders: folders),
                                                scripts: candidate.baseURL(nil, folders: []), allowed: allowed)
            }
            let grant = webSessions.issue(session: .init(string: cookie.string), scope: candidate.scope)
            let result = try await asset.response(to: req, baseURL: candidate.baseURL(grant.id, folders: folders),
                                                  scripts: candidate.baseURL(grant.id, folders: []), allowed: allowed)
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

/// Közvetlen fájlcím: a böngészőben megnyitható típus (kép, hang, videó, szöveg)
/// a helyén nyílik meg, a többi letöltésként jön (`?dl`: mindig letöltés). A fájl soha nem fut a ThinkNodes címén:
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
    let download = queryKeys(req).contains("dl")
    let result = try await req.streamFile(file)
    result.headers.replaceOrAdd(name: .contentType, value: inline && !download ? mime : "application/octet-stream")
    result.headers.replaceOrAdd(name: .contentDisposition, value: inline && !download ? "inline" : attachmentDisposition(name))
    result.headers.replaceOrAdd(name: "X-Content-Type-Options", value: "nosniff")
    result.headers.replaceOrAdd(name: .cacheControl, value: "no-store")
    let svg = mime == "image/svg+xml" ? "; style-src 'unsafe-inline'; img-src data:; font-src data:" : ""
    result.headers.replaceOrAdd(name: "Content-Security-Policy", value: "sandbox; default-src 'none'" + svg)
    return result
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


// MARK: Szkript nélküli űrlapok (Új projekt / mappa / munkalap)

/// „Új projekt / mappa / munkalap”: lenyíló kis űrlap (név + Létrehozás), JavaScript nélkül is (`/api/create-form`, utána a
/// szerkesztő nyílik). Szkripttel a gombra kattintva a névadó ablak jön (cards.js `.new-worksheet`), az űrlap nem nyílik le.
/// `parent`: a szülőmappa címe (projektnél nil), `back`: hibánál ide tér vissza (`create=error`).
private func newItemControl(kind: String, label: String, icon: String, parent: String?, csrf: String, back: String, summaryClass: String) -> String {
    let target = "/api/create-form" + (parent.map { "/" + $0 } ?? "")
    return """
        <details class="new-item"><summary class="\(summaryClass) new-worksheet" data-kind="\(kind)">\(uiIcon(icon))\(label)</summary>\
        <form method="post" action="\(target)" class="new-item-form panel">\(csrfInput(csrf))<input type="hidden" name="kind" value="\(kind)">\
        <input type="hidden" name="back" value="\(escaped(back))"><input type="text" name="name" required maxlength="180" placeholder="Név" aria-label="\(label): név">\
        <button type="submit" class="button small primary">\(uiIcon("plus"))Létrehozás</button></form></details>
        """
}

// MARK: Letölthető fájlok

/// A letölthető fájlok egy sora (az oldaltérképen és a fájlok oldalán, `.file-grid` rácsban): a név a fájl közvetlen
/// címével, a dátum, a méret (publikus jelzéssel), és ha egyik lapon sincs rajta (`linked`: a lapokon használt fájlok), jelölés.
private func downloadRow(_ file: FolderListing.File, folderURL: String, linked: Set<String>, actions: String = "") -> String {
    let href = "/" + folderURL + "/" + WebPresentationRequest.encodeAsset(file.name)
    let date = file.modified.map(fileDateText) ?? ""
    let size = [fileSizeText(file.size), file.publicAccess ? "publikus" : nil].compactMap { $0 }.joined(separator: " · ")
    let unlinked = !linked.contains(folderURL + "/" + file.name)
    let mark = unlinked ? "<span class=\"file-unlinked\" title=\"Egyik lapon sincs rajta\">nincs lapon</span>" : ""
    // A kezelés („⋯”) a sor elején, a név előtt (a fa vonala mellett).
    return "<li\(unlinked ? " class=\"is-unlinked\"" : "")>\(actions)<a class=\"file-name\" href=\"\(href)\" target=\"_blank\" rel=\"noopener\">\(uiIcon("file"))<span>\(escaped(file.name))</span>\(mark)</a><small class=\"file-meta file-date muted\">\(escaped(date))</small><small class=\"file-meta file-size muted\">\(escaped(size))</small></li>"
}

/// A fájlsor dátuma („2026. 12. 07. 10:58”). A formázó szálanként egyszer készül (soronként új formázó volt: a nagy
/// oldaltérképen több száz), és egy szálon belül használt (Linuxon a közös formázó nem szálbiztos).
private func fileDateText(_ date: Date) -> String {
    let key = "thinknodes.fileDates"
    if let known = Thread.current.threadDictionary[key] as? DateFormatter { return known.string(from: date) }
    let dates = DateFormatter()
    dates.locale = Locale(identifier: "hu_HU")
    dates.dateFormat = "yyyy. MM. dd. HH:mm"
    Thread.current.threadDictionary[key] = dates
    return dates.string(from: date)
}

/// Egy fájl kezelése az oldaltérképen (szerkesztési joggal): lenyíló kis menü három űrlappal – átnevezés, publikus jog,
/// lomtárba. JavaScript nélkül is működik (a szerver az oldaltérképre irányít vissza: `/api/folder-form/…`); szkripttel
/// újratöltés nélkül (sitemap.js), a lomtárba tétel megerősítéssel (`data-confirm`).
/// `pick`: a célmappa-lista nem kerül a sorba (a nagy oldaltérkép fájlonként ismételt listája megabájtos volt): a választó
/// üres, a sitemap.js a menü lenyitásakor tölti fel az oldal egyetlen `<template id="move-targets">` listájából; szkript
/// nélkül a link (`pick`) ugyanezt az oldalt nyitja meg úgy, hogy ennél a fájlnál a teljes lista benne van.
private func fileActions(_ file: FolderListing.File, folderURL: String, hidden: String, targets: [MoveTarget] = [], options: String? = nil,
                         pick: String? = nil) -> String {
    let target = "/api/folder-form/" + folderURL
    func form(_ action: String, _ inner: String, confirm: String? = nil) -> String {
        "<form method=\"post\" action=\"\(target)\"\(confirm.map { " data-confirm=\"\(escaped($0))\"" } ?? "")>\(hidden)<input type=\"hidden\" name=\"action\" value=\"\(action)\"><input type=\"hidden\" name=\"name\" value=\"\(escaped(file.name))\">\(inner)</form>"
    }
    let rename = form("rename-file", "<input type=\"text\" name=\"value\" required maxlength=\"180\" value=\"\(escaped(file.name))\" aria-label=\"Új fájlnév · \(escaped(file.name))\"><button type=\"submit\" class=\"button small\">\(uiIcon("edit"))Átnevezés</button>")
    let visibility = form("public-file", "<input type=\"hidden\" name=\"value\" value=\"\(!file.publicAccess)\"><button type=\"submit\" class=\"button small\">\(uiIcon("butterfly"))\(file.publicAccess ? "Publikus jog visszavonása" : "Publikussá tétel")</button>")
    let trash = form("trash-file", "<button type=\"submit\" class=\"button small\">\(uiIcon("trash"))Lomtárba</button>",
                     confirm: "Lomtárba helyezed: " + file.name + "?\nA rá hivatkozó dobozok üresek maradnak, amíg vissza nem állítod.")
    // `options`: a célmappák kész `<option>`-listája (mappánként egyszer; a nagy oldaltérképen fájlonként épült újra).
    let list = options ?? moveOptions(targets, excluding: folderURL)
    let select = pick.map { "<select name=\"value\" required data-move-targets data-exclude=\"\(escaped(folderURL))\" aria-label=\"\(escaped("Célmappa · " + file.name))\"></select><noscript><a class=\"button small\" href=\"\(escaped($0))\">Célmappa választása…</a></noscript>" }
        ?? "<select name=\"value\" required aria-label=\"\(escaped("Célmappa · " + file.name))\">" + list + "</select>"
    let move = list.isEmpty ? "" : form("move-file", select + "<button type=\"submit\" class=\"button small\">\(uiIcon("folder"))Áthelyezés</button>")
    return "<details class=\"file-actions\"><summary class=\"button small\" aria-label=\"Kezelés · \(escaped(file.name))\" title=\"Kezelés\">\(uiIcon("more"))</summary><div class=\"file-actions-panel panel\">\(rename)\(move)\(visibility)\(trash)</div></details>"
}

/// Az áthelyezés egy célmappája az oldaltérképen: a mappa címe (`value`, kódolt részek `/`-rel) és a megjelenített neve.
struct MoveTarget { let value: String; let label: String; let parts: [String] }

/// A célmappa választója az áthelyezés űrlapján (`value` mező; a projekt mappái a nevük láncával).
private func moveSelect(_ targets: [MoveTarget], label: String) -> String {
    "<select name=\"value\" required aria-label=\"\(escaped(label))\">" + moveOptions(targets, excluding: nil) + "</select>"
}

/// A célmappák `<option>`-listája (`excluding`: a fájl saját mappája kimarad); üres, ha nincs más cél.
private func moveOptions(_ targets: [MoveTarget], excluding folderURL: String?) -> String {
    targets.filter { $0.value != folderURL }.map { "<option value=\"\(escaped($0.value))\">\(escaped($0.label))</option>" }.joined()
}

/// A projekt letölthető fájljai külön oldalon (`/<projekt>/files`, a Loghoz hasonlóan: közös fejléc, Vissza): mappánként a
/// fájlok listája, egymás alatt. Aki a projektet olvashatja, láthatja – publikus projektnél belépés nélkül is.
private func filesPage(project: String, title: String, tree: FolderTree, linked: Set<String>, session: SessionInfo, back: String, labels: [String]) -> Response {
    let groups = tree.folders.filter { !$0.files.isEmpty }.map { list -> String in
        let url = list.folder.folderURL
        let place = list.folder.parts.count == 1 ? (list.title ?? title) : (list.title ?? list.folder.name)
        let path = list.folder.parts.dropFirst().joined(separator: "/")
        return """
            <section class="files-group">
              <h2><a href="/\(url)/?map">\(uiIcon("folder"))<span>\(escaped(place))</span></a> <small class="muted">\(path.isEmpty ? "" : escaped(path) + " · ")\(list.files.count) fájl</small></h2>
              <ul class="file-grid">\(list.files.map { downloadRow($0, folderURL: url, linked: linked) }.joined())</ul>
            </section>
            """
    }
    let total = tree.folders.reduce(0) { $0 + $1.files.count }
    let omitted = tree.omitted > 0 ? "<p class=\"muted\">… és még \(tree.omitted) almappa, ezek fájljai a mappák oldalán.</p>" : ""
    return htmlPage(title: "Fájlok · \(title)", body: """
        \(siteHeader(path: WorksheetPath.encodeSegment(project), project: project, user: session.user, csrf: session.csrf, back: back, labels: labels, here: "/" + WorksheetPath.encodeSegment(project) + "/?map", next: "/" + WorksheetPath.encodeSegment(project) + "/?file"))
        <main class="shell files-page" id="files">
          <div class="page-heading"><h1>Letölthető fájlok <small class="muted">\(total)</small></h1></div>
          \(groups.isEmpty ? "<p class=\"muted\">A projektben nincs letölthető fájl.</p>" : groups.joined())
          \(omitted)
        </main>
        """)
}

// MARK: Oldaltérkép

/// A rajzolás alapjának jele a képek `ETag`-jében (Themes.renderEpoch): új rajzoló vagy új témák után a böngésző újra
/// letölti a rajzot; sima újraindítás után nem.
private let serverStartTag = String(Int(Themes.renderEpoch.timeIntervalSince1970), radix: 36)

/// A projekt egy jelenlévője az oldaltérkép Szerkesztők szekciójában (a helyeivel: Collaboration.projectPeople).
private typealias SitemapPerson = ProjectPerson

/// Az oldaltérkép csevegés-szekciója: a projekt csevegésének legutóbbi üzenetei.
private struct SitemapChat: Sendable {
    let project: String
    let messages: [ChatMessage]
    /// A projekt jelenlévői (Collaboration.projectPeople): a Szerkesztők szekcióhoz.
    var people: [SitemapPerson] = []
    var guests = 0
    /// A projekt tagjai (létrehozó, szerkesztők): a Szerkesztők szekció listája.
    var members: [String] = []
    /// A Szerkesztők felirat gomb (a Szerkesztők kezelését nyitja): a projekt adminisztrátorának és tagjainak.
    var editorsButton = false
    /// A Chat oldalon: a korlát miatt nem látszó korábbi üzenetek száma.
    var earlier = 0
    /// A Chat oldal lapja visszafelé (`?chat&older=N`): 0 a legújabb üzenetek, N-nél N × `chatPageLimit` legújabb kimarad.
    var older = 0
    /// A kérő adminisztrátor: a Chat oldalon bárki üzenetét törölheti (különben csak a sajátját).
    var admin = false
    /// A projekt csevegés-csatornája (`PageUpdates.Scope.chat`): új üzenetnél csak ez a szekció frissül, nem az egész oldal.
    let updates: PageUpdates.Subscription
}

/// A jelenlévő felugró adatai (peer-popup.js): `{places: [szöveg], away: szöveg?}` JSON-ként.
private func peerInfoJSON(_ places: [String], away: String?) -> String {
    struct Info: Encodable { let places: [String]; let away: String? }
    return (try? JSONEncoder().encode(Info(places: places, away: away))).map { String(decoding: $0, as: UTF8.self) } ?? "{}"
}

/// A Chat oldalon (`/<projekt>/?chat`) legfeljebb ennyi üzenet látszik egy lapon (alapból a legutóbbiak; a korábbiak
/// `?chat&older=N` lapjain).
private let chatPageLimit = 1000

/// A Chat oldal `older`. lapjának üzenetei (visszafelé lapozva) és az előttük maradó üzenetek száma.
private func chatPage(_ messages: [ChatMessage], older: Int) -> (messages: [ChatMessage], earlier: Int, older: Int) {
    let pages = max(0, (messages.count - 1) / chatPageLimit)
    let older = min(max(0, older), pages)
    let end = messages.count - older * chatPageLimit, start = max(0, end - chatPageLimit)
    return (Array(messages[start..<end]), start, older)
}

/// Az oldaltérkép csevegés-szekciója (a teljes oldalban és külön, a `/api/chat-section/…` címen is): a projekt legutóbbi
/// üzenetei és az űrlap. Szkript nélkül sima űrlap (a szerver visszairányít); szkripttel a sitemap.js helyben küldi, és a
/// projekt csevegés-csatornájára (`data-updates-*`) figyelve új üzenetnél csak ezt a szekciót kéri le újra.
/// `full`: a Chat oldal változata – a teljes csevegés napokra bontva, a fejléc gombja nélkül. `from`: a Chat gomb
/// Vissza-címe (az oldaltérkép, ahonnan nyílik).
private func sitemapChatSection(_ chat: SitemapChat, me: String, sheet: String?, csrf: String, failed: Bool = false, full: Bool = false, from: String? = nil) -> String {
    let times = DateFormatter(), days = DateFormatter(), dayKey = DateFormatter()
    times.locale = Locale(identifier: "hu_HU")
    times.dateFormat = full ? "HH:mm" : "MMM d. HH:mm"
    days.locale = Locale(identifier: "hu_HU")
    days.dateFormat = "yyyy. MMMM d., EEEE"
    dayKey.dateFormat = "yyyy-MM-dd"
    let needle = "@" + me.lowercased()
    var day = ""
    let lines = chat.messages.map { message in
        let mentioned = message.author != me && message.text.lowercased().contains(needle)
        // A Chat oldalon napváltáskor elválasztó sor a nap nevével.
        var separator = ""
        if full, dayKey.string(from: message.time) != day {
            day = dayKey.string(from: message.time)
            separator = "<li class=\"chat-day\"><span>\(escaped(days.string(from: message.time)))</span></li>"
        }
        // A Chat oldalon a saját (adminisztrátornak bármely) üzenet törölhető: kis űrlap, szkript nélkül is (sitemap.js
        // szkripttel megerősítést kér és helyben frissít).
        let remove = full && (message.author == me || chat.admin)
            ? "<form method=\"post\" action=\"/api/chat-form/\(WorksheetPath.encodeSegment(chat.project))\" class=\"chat-delete\" data-chat-delete>\(csrfInput(csrf))"
                + "<input type=\"hidden\" name=\"delete\" value=\"\(escaped(message.id))\"><input type=\"hidden\" name=\"full\" value=\"1\">"
                + (chat.older > 0 ? "<input type=\"hidden\" name=\"older\" value=\"\(chat.older)\">" : "")
                + "<button type=\"submit\" title=\"Üzenet törlése\" aria-label=\"Üzenet törlése\">\(uiIcon("trash"))</button></form>"
            : ""
        // `data-id` mindenhol: az élő frissítés ezzel párosítja az üzeneteket (page-updates.js `morph`), így új üzenetnél csak
        // az új kártya kerül be, a többi nem cserélődik és nem villan.
        return separator + """
            <li class="sitemap-chat-line\(message.author == me ? " is-mine" : "")\(mentioned ? " is-mention" : "")" data-id="\(escaped(message.id))">\
            <span class="sitemap-chat-head">\(avatarMarkup(message.avatar ?? 1, color: message.color ?? "#888888", photo: message.photo, classes: "track-avatar"))\
            <strong class="track-person-name" data-color="\(escaped(message.color ?? ""))">\(escaped(message.author))</strong>\(message.ai == true ? aiBadge : "")\
            <time datetime="\(ISO8601DateFormatter().string(from: message.time))">\(times.string(from: message.time))</time>\(remove)</span>\
            <span class="sitemap-chat-text">\(escaped(message.text))</span></li>
            """
    }.joined()
    let sheetField = sheet.map { "<input type=\"hidden\" name=\"sheet\" value=\"\(escaped($0))\">" } ?? ""
    let fullField = full ? "<input type=\"hidden\" name=\"full\" value=\"1\">" : ""
    let last = chat.messages.last.map { " data-last=\"\(ISO8601DateFormatter().string(from: $0.time))\"" } ?? ""
    let sheetQuery = sheet.map { " data-sheet=\"\(escaped($0))\"" } ?? ""
    // Szerkesztők: a felirat gomb (a Projekt beállítások Szerkesztők kezelését nyitja; a projekt adminisztrátorának és
    // tagjainak), utána a projekt tagjai (létrehozó, szerkesztők), majd a többi jelenlévő. Aki most a projektben van (a
    // projekt lapjainak szobáiból), avataros gomb; a többi tag sima, kattintható név. Mindkettő a nevét megemlítve (@név) a
    // csevegés üzenetmezőjébe teszi (sitemap.js). A vendégek nem csevegnek: csak a számuk látszik. A saját név nem
    // látszik. Az egér a gomb fölött: felugró ablak a helyeivel (peer-popup.js, `data-peer-info`); a szürke gomb oka is ott.
    let others = chat.people.filter { $0.name != me }
    func button(_ person: SitemapPerson) -> String {
        // A megjeleníthető név (Fiókom) látszik; a megemlítés a felhasználónévvel megy (`data-mention`).
        let shown = person.display ?? person.name
        let info = peerInfoJSON(person.places.map(\.label), away: person.away ? "Szürke: egyik helyén sincs a fókusz – másik ablak vagy böngészőfül van előtérben." : nil)
        return "<button type=\"button\" class=\"button small participant\" data-mention=\"\(escaped(person.name))\" data-peer-info=\"\(escaped(info))\"\(person.away ? " data-away" : "") aria-label=\"\(escaped(shown)): megemlítés a csevegésben\"\(person.display == nil ? "" : " title=\"@" + escaped(person.name) + "\"")>\(avatarMarkup(person.avatar, color: person.color, photo: person.photo, classes: "peer-avatar"))<span class=\"track-person-name\" data-color=\"\(escaped(person.color))\">\(escaped(shown))</span></button>"
    }
    let online = Dictionary(others.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
    let memberItems = chat.members.filter { $0 != me }.map { name in
        online[name].map(button) ?? "<button type=\"button\" class=\"person-link\" data-mention=\"\(escaped(name))\" title=\"Nincs most a projektben\" aria-label=\"\(escaped(name)): megemlítés a csevegésben\">\(escaped(name))</button>"
    }
    let visitors = others.filter { !chat.members.contains($0.name) }.map(button)
    let people = (memberItems + visitors).joined()
    let guests = chat.guests > 0 ? "<span class=\"muted sitemap-guests\">+ \(chat.guests) vendég</span>" : ""
    let editorsHeading = chat.editorsButton
        ? "<a class=\"button small section-button\" href=\"/\(WorksheetPath.encodeSegment(chat.project))/?map&amp;tab=set&amp;team\" data-open-editors>\(uiIcon("users"))Szerkesztők</a>"
        : "Szerkesztők"
    let usersSection = """
        <section class="sitemap-section sitemap-users" data-sitemap-users>
          <h2>\(editorsHeading)</h2>
          \(people.isEmpty && guests.isEmpty ? "<p class=\"muted\">Rajtad kívül nincs szerkesztő, és most senki sincs a projektben.</p>" : "<div class=\"sitemap-people\">\(people)\(guests)</div>")
        </section>
        """
    // A fejléc: az oldaltérképen a Chat gomb a teljes oldalra visz; a Chat oldalon a korlát miatt nem látszó üzenetek száma.
    let project = WorksheetPath.encodeSegment(chat.project)
    // A Chat oldal lapozása: a korábbi üzenetek lapja (visszafelé), illetve egy korábbi lapról vissza a legújabbakra.
    let backQuery = from.map { "&amp;from=" + escaped(encodeQuery($0)) } ?? ""
    let pager = [chat.earlier > 0 ? "<a class=\"button small\" href=\"/\(WorksheetPath.encodeSegment(chat.project))/?chat&amp;older=\(chat.older + 1)\(backQuery)\">Korábbi üzenetek (\(chat.earlier))</a>" : nil,
                 chat.older > 0 ? "<a class=\"button small\" href=\"/\(WorksheetPath.encodeSegment(chat.project))/?chat\(chat.older > 1 ? "&amp;older=\(chat.older - 1)" : "")\(backQuery)\">Újabb üzenetek</a>" : nil].compactMap { $0 }
    let head = full
        ? (pager.isEmpty ? "" : "<p class=\"chat-earlier\">\(pager.joined(separator: " "))</p>")
        : "<h2><a class=\"button small section-button\" href=\"/\(project)/?chat\(from.map { "&amp;from=" + escaped(encodeQuery($0)) } ?? "")\">\(uiIcon("comment"))Chat</a></h2>"
    return usersSection + """
        <section class="sitemap-section sitemap-chat\(full ? " chat-full" : "")" id="sitemap-chat" data-sitemap-chat data-chat-project="\(escaped(project))"\(last)\(sheetQuery)\(full ? " data-full=\"1\"" : "")\(chat.older > 0 ? " data-older=\"\(chat.older)\"" : "") \
        data-updates-id="\(chat.updates.id.uuidString)" data-updates-version="\(chat.updates.version.uuidString)">
          \(head)
          \(failed ? "<p class=\"error\" role=\"alert\">Az üzenet nem ment el.</p>" : "")
          \(lines.isEmpty ? "<p class=\"muted\">Még nincs üzenet a projektben.</p>" : "<ol class=\"sitemap-chat-list\" data-chat-list>\(lines)</ol>")
          <form method="post" action="/api/chat-form/\(project)" class="sitemap-chat-form">\(csrfInput(csrf))\(sheetField)\(fullField)\
          <textarea name="text" rows="\(full ? 3 : 2)" maxlength="\(chatMessageLimit)" required aria-label="Üzenet" placeholder="Üzenet… (Enter: küldés, Shift+Enter: új sor; @név: megemlítés)"></textarea>\
          <button class="button" type="submit">\(uiIcon("send"))Küldés</button></form>
        </section>
        """
}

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
private func sitemapResponse(_ req: Request, folder: WorksheetPath, selected: WorksheetPath? = nil, identity: SessionInfo, store: WorksheetStore, track: TrackStore,
                             updates: PageUpdates.Subscription, pages: PageUpdates,
                             people: @escaping @Sendable (String) -> (users: [ProjectPerson], guests: Int) = { _ in ([], 0) }) async throws -> Response {
    let tree: FolderTree, log: SitemapLog?, social: SocialMeta?, labels: [String], chat: SitemapChat?
    // A projekt saját képe (Projekt beállítások): van-e, és a választható képek (csak kezelési joggal).
    let picture: (current: Date?, sources: [String])
    // A projekt lomtára (a projekt oldalán, szerkesztési joggal).
    let trash: [WorksheetStore.TrashEntry]
    do {
        (tree, log, social, labels, chat, picture, trash) = try await req.application.threadPool.runIfActive {
            let tree = try store.folderTree(folder, user: identity.user, unlocks: identity.unlocks)
            let labels = store.folderTitles(folder.parts)
            // Közösségi előnézet csak belépés nélkül is olvasható (publikus) mappán: a mappa fő munkalapjának képével.
            let main = tree.listing.sheets.first { $0.path.isMain } ?? tree.listing.sheets.first
            let social: SocialMeta? = main.flatMap { item in
                guard store.publiclyReadable(item.path), SocialImage.available, let origin = WebAsset.origin(of: req) else { return nil }
                return SocialMeta(title: item.worksheet.title, description: item.worksheet.text.map(plainSummary) ?? "Munkalap a ThinkNodesban.",
                                  url: origin + folder.folderAddress, image: origin + "/api/social/" + item.path.url + "?v=\(item.worksheet.revision)")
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
                    people[name] = .init(name, settings: settings, photos: identity.user != nil)
                }
                // A csoportok tagsága csak annak megy ki, aki írhat; a kérő saját csoportjai a „neked szól” jelhez kellenek.
                let writer = access.rights.write && access.rights.user != nil
                let groups = snapshot.groups.map { group in
                    writer || (snapshot.me.map(group.members.contains) ?? false) ? group : TrackGroup(name: group.name, members: [])
                }
                log = SitemapLog(tickets: shown, more: max(0, listed.count - 12), total: snapshot.tickets.filter { $0.trashed == nil }.count,
                                 context: TrackRowContext(unseen: unseen, people: people, groups: groups, me: snapshot.me,
                                                          linkBase: folder.logAddress + "&from=" + encodeQuery(mapAddress(folder.folderURL))))
            }
            // A projekt csevegése (csak belépve; a legutóbbi 30 üzenet).
            let project = folder.parts[0]
            let chat: SitemapChat? = identity.user == nil ? nil
                : (try? store.chat(project: project, user: identity.user, unlocks: identity.unlocks)).map {
                    var chat = SitemapChat(project: project, messages: Array($0.suffix(30)), updates: pages.subscribe(.chat(project)))
                    let present = people(project)
                    chat.people = present.users
                    chat.guests = present.guests
                    chat.members = store.projectMembers(project)
                    chat.editorsButton = identity.user?.role == .admin || chat.members.contains(identity.user?.name ?? "")
                    return chat
                }
            let picture = (current: store.projectPictureDate(project),
                           sources: folder.parts.count == 1 ? store.projectPictureSources(project, user: identity.user, unlocks: identity.unlocks) : [])
            let trash = folder.parts.count == 1 ? ((try? store.trashContents(project, user: identity.user, unlocks: identity.unlocks)) ?? []) : []
            return (tree, log, social, labels, chat, picture, trash)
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
    let projectDates = folder.parts.count == 1 ? store.projectDates(folder.parts[0]) : (created: nil, edited: nil)
    // A .web mappák tartalma (a fában mappaként nyithatók; docs/web-frissites-plan.md 5.), hivatkozásuk szerint.
    let webContents: [String: WebContents] = tree.folders.allSatisfy({ $0.webs.isEmpty }) ? [:]
        : try await req.application.threadPool.runIfActive {
            var result: [String: WebContents] = [:]
            for list in tree.folders {
                for name in list.webs {
                    let reference = (list.folder.parts.dropFirst() + [name + ".web"]).joined(separator: "/")
                    result[reference] = try? store.webContents(project: folder.parts[0], reference: reference, user: identity.user, unlocks: identity.unlocks)
                }
            }
            return result
        }
    // Az áthelyezés célpontjai (fájl és almappa „⋯” menüje): a projekt mappái, szerkesztési joggal.
    let moveTargets: [MoveTarget] = identity.user != nil && tree.folders.contains(where: { $0.access.editable })
        ? try await req.application.threadPool.runIfActive {
            store.projectFolders(folder.parts[0]).map {
                MoveTarget(value: $0.path.parts.map(WorksheetPath.encodeSegment).joined(separator: "/"), label: $0.label, parts: $0.path.parts)
            }
        } : []
    return sitemapPage(req, tree: tree, selected: selected, log: log, social: social, labels: labels, picture: picture, trash: trash, projectDates: projectDates, session: identity, updates: updates,
                       editorAccounts: accounts, linkedFiles: linked, chat: chat, webContents: webContents, moveTargets: moveTargets)
}

/// A lap leírása egy sorban (közösségi előnézet leírása).
private func plainSummary(_ text: String) -> String { text.split(whereSeparator: \.isWhitespace).joined(separator: " ") }

/// A részfa egy lapjának útvonala a mappához képest (`almappa/lapnév`; a mappa lapjánál a lapnév): a `?page=` értéke.
private func sheetRelative(_ path: WorksheetPath, to folder: WorksheetPath) -> String {
    (path.parts.dropFirst(folder.parts.count) + [path.sheet ?? path.name]).joined(separator: "/")
}

private func sitemapPage(_ req: Request, tree: FolderTree, selected: WorksheetPath? = nil, log: SitemapLog?, social: SocialMeta? = nil, labels: [String] = [],
                         picture: (current: Date?, sources: [String]) = (nil, []), trash: [WorksheetStore.TrashEntry] = [],
                         projectDates: (created: Date?, edited: Date?) = (nil, nil), session: SessionInfo, updates: PageUpdates.Subscription, editorAccounts: [String] = [],
                         linkedFiles: Set<String> = [], chat: SitemapChat? = nil, webContents: [String: WebContents] = [:], moveTargets: [MoveTarget] = []) -> Response {
    let listing = tree.listing, folder = listing.folder, access = listing.access
    // A mappa lapja (a fejléc helyi menüje és a csevegés ehhez kötődik): a főlap, ennek hiányában az első lap. A nagy
    // megtekintő vászon megszűnt (2026-12-03): az oldaltérképen csak a lapok bélyegképei vannak.
    let current = listing.sheets.first { $0.path.isMain } ?? listing.sheets.first
    // A kijelölt lap (`page`), hiányában a mappa főlapja: a kártyája jelölve (`aria-current`).
    let chosen = (selected ?? current?.path)?.url
    // A mutatott lap a mappához viszonyítva: az űrlapok és a visszatérési címek ezt viszik tovább.
    let shownPage = selected.map { sheetRelative($0, to: folder) }
    let dates = DateFormatter()
    dates.locale = Locale(identifier: "hu_HU")
    dates.dateFormat = "yyyy. MM. dd. HH:mm"

    // Fa: mappánként a lapok kártyái (a meglévő kártyaforma és jelzők: a helyi menüt a cards.js adja), a prezentációk,
    // majd az almappák – `<details>`-ben, így szkript nélkül is összecsukhatók.
    // A kártya címe a lap címe: a szerkesztőt nyitja (szkript nélkül is). A lap útvonala a `data-path`-ban (a helyi menü
    // és az áthúzás ezt használja).
    func card(_ item: FolderListing.Sheet) -> String {
        // Az almappa főlapjának kártyáján a mappa adatai (a helyi menüben: Mappa átnevezése / lomtárba).
        let folderTitle = tree.folders.first { $0.folder.parts == item.path.parts }?.title ?? item.path.parts.last!
        let folderData = item.path.isMain && item.path.parts.count > folder.parts.count
            ? "data-folder-title=\"\(escaped(folderTitle))\" data-folder-name=\"\(escaped(item.path.parts.last!))\" data-folder-parent=\"\(item.path.parts.dropLast().map(WorksheetPath.encodeSegment).joined(separator: "/"))\"" : ""
        // Az átnevezés kezdőértéke: a lap címe (a mappáé a beállításfájlból jön, a fában).
        let titleData = "data-title=\"\(escaped(item.worksheet.title))\""
        return """
            <li class="tree-sheet">
              <a class="sub-preview preview-link" data-scope="sheet" data-main="\(item.path.isMain)" data-path="\(item.path.url)" \(titleData) \(folderData) \(menuState(item.access.sheetRule)) data-manage="\(item.access.manageable)" href="\(item.path.address)" data-map="\(item.path.mapAddress)"\(item.path.url == chosen ? " aria-current=\"true\"" : "") title="Megnyitás a szerkesztőben">
                <strong class="tree-sheet-title"><span>\(sheetMark(item.path.isMain))\(escaped(item.worksheet.title))\(item.access.hidden ? " <small class=\"muted\">· rejtett</small>" : "")</span></strong>
                \(thumbnailFrame(item.path, revision: item.worksheet.revision, stamp: item.thumbnail, locked: item.access.locked))
              </a>
            </li>
            """
    }
    // Fájlművelet / feltöltés (űrlap szkript nélkül) hibája: a vászon alatti eszközök között.
    let filesFailed = req.query[String.self, at: "err"].flatMap { $0.hasPrefix("file-") ? FileFailure(rawValue: String($0.dropFirst(5))) ?? .other : nil }
        .map { "<p class=\"error\" role=\"alert\">\(escaped($0.message))</p>" } ?? ""
    // A fájlsorok kezelő űrlapjainak rejtett mezői: utána vissza ide, a mutatott lappal.
    let movingFile = req.query[String.self, at: "move"]
    var movePicker = false
    let fileFormFields = csrfInput(token(req)) + "<input type=\"hidden\" name=\"page\" value=\"\(escaped(folder.folderURL))\">"
        + (shownPage.map { "<input type=\"hidden\" name=\"sheet\" value=\"\(escaped($0))\">" } ?? "")
    // A mappa letölthető fájljai: a vászon alatt a mappa lapjai után, a fában mappánként a lapok kártyái után (a külön Fájlok
    // szekció megszűnt, 2026-12-02). Kezelés (átnevezés, publikus jog, lomtárba) szerkesztési joggal.
    func fileList(_ list: FolderListing) -> String {
        guard !list.files.isEmpty else { return "" }
        let url = list.folder.folderURL, manage = session.user != nil && list.access.editable
        // A célmappák listája egyszer az oldalon (`move-targets`); a sorban csak annál a fájlnál, amelyet a szkript nélküli
        // link kért (`move=<mappa>/<fájl>`).
        let options = manage ? moveOptions(moveTargets, excluding: url) : ""
        if !options.isEmpty { movePicker = true }
        let rows = list.files.prefix(200).map { file in
            let key = url + "/" + file.name
            let pick = movingFile == key ? nil : mapAddress(folder.folderURL, page: shownPage) + "&move=" + encodeQuery(key) + "#sitemap-tree"
            return downloadRow(file, folderURL: url, linked: linkedFiles, actions: manage ? fileActions(file, folderURL: url, hidden: fileFormFields, options: options, pick: pick) : "")
        }
        let more = list.files.count > 200 ? "<p class=\"muted\">… és még \(list.files.count - 200) fájl (Files).</p>" : ""
        return "<ul class=\"file-grid tree-files\(manage ? " with-actions" : "")\">\(rows.joined())</ul>" + more
    }
    // A fájlok becsukható blokkban (mint a Weboldalak és a Mappák), alapból csukva; zárójelben a fájlok száma. A vászon
    // alatt (`root`) szekciócímmel, a fában mappaként. A nyitott / csukott állapot az élő frissítés után is megmarad
    // (sitemap.js `data-web-key`).
    func filesToggle(_ list: FolderListing, root: Bool) -> String {
        let rows = fileList(list)
        guard !rows.isEmpty else { return "" }
        let key = escaped("#files:" + list.folder.folderURL), count = list.files.count
        if root {
            return "<details class=\"section-toggle tree-files-section\" data-web-key=\"\(key)\"><summary><h2>Files <small class=\"muted\">(\(count))</small></h2></summary>\(rows)</details>"
        }
        return "<details class=\"tree-folder tree-files-folder\" data-web-key=\"\(key)\"><summary><span class=\"tree-web-name\">\(uiIcon("file"))<span>Files</span></span> <small class=\"muted\">(\(count))</small></summary>"
            + "<div class=\"tree-children\">\(rows)</div></details>"
    }
    // A .web mappa a fában (terv 5.): lenyitva a tartalma – almappák és fájlok, a fájl a .web címén nyílik; kezelési joggal
    // minden elemen „⋯” menü (feltöltés ide / csere, új mappa, átnevezés, lomtárba). A név a weboldalt nyitja új lapon.
    // `data-web-key`: a lenyitott állapot az élő frissítés után is megmarad (sitemap.js).
    func webBranch(_ list: FolderListing, _ name: String) -> String {
        let url = list.folder.folderURL
        let reference = (list.folder.parts.dropFirst() + [name + ".web"]).joined(separator: "/")
        let href = "/\(url)/\(encodeWebAsset(name + ".web"))/"
        guard let contents = webContents[reference] else {
            return "<ul class=\"worksheet-links tree-webs\"><li><a href=\"\(href)\" target=\"_blank\" rel=\"noopener\">\(uiIcon("website"))<span>\(escaped(name))</span></a></li></ul>"
        }
        let manage = session.user != nil && contents.manageable
        func form(_ action: String, _ path: [String], _ inner: String, confirm: String? = nil) -> String {
            "<form method=\"post\" action=\"/api/web-form/\(url)\"\(confirm.map { " data-confirm=\"\(escaped($0))\"" } ?? "")>\(fileFormFields)"
                + "<input type=\"hidden\" name=\"action\" value=\"\(action)\"><input type=\"hidden\" name=\"web\" value=\"\(escaped(reference))\">"
                + "<input type=\"hidden\" name=\"path\" value=\"\(escaped(path.joined(separator: "/")))\">\(inner)</form>"
        }
        // Egy elem „⋯” menüje (nil: a .web gyökere).
        func actions(_ entry: WebContents.Entry?) -> String {
            guard manage else { return "" }
            let path = entry?.path ?? [], label = entry?.name ?? name
            let folder = entry?.children != nil || entry == nil
            var items: [String] = []
            if folder {
                items.append("<button type=\"button\" class=\"button small web-upload-open\" data-web-dir=\"\(escaped(path.joined(separator: "/")))\" hidden data-needs-script>\(uiIcon("upload"))Feltöltés ide</button>")
                items.append(form("mkdir", path, "<input type=\"text\" name=\"value\" required maxlength=\"180\" placeholder=\"Új mappa neve\" aria-label=\"Új mappa · \(escaped(label))\"><button type=\"submit\" class=\"button small\">\(uiIcon("folder"))Új mappa</button>"))
            } else {
                items.append("<button type=\"button\" class=\"button small web-upload-open\" data-web-dir=\"\(escaped(path.dropLast().joined(separator: "/")))\" data-web-name=\"\(escaped(label))\" hidden data-needs-script>\(uiIcon("upload"))Csere…</button>")
            }
            if entry == nil {
                // A .web egésze: átnevezés (a linkek követik), nyilvános ki / be, lomtárba.
                items.append(form("web-rename", [], "<input type=\"text\" name=\"value\" required maxlength=\"80\" value=\"\(escaped(name))\" aria-label=\"A weboldal új neve · \(escaped(name))\"><button type=\"submit\" class=\"button small\">\(uiIcon("edit"))Weboldal átnevezése</button>"))
                items.append(form("web-public", [], "<input type=\"hidden\" name=\"value\" value=\"\(contents.publicWeb ? "internal" : "public")\"><button type=\"submit\" class=\"button small\">\(uiIcon(contents.publicWeb ? "folder" : "butterfly"))\(contents.publicWeb ? "Nem nyilvános" : "Nyilvános")</button>"))
                items.append(form("web-trash", [], "<button type=\"submit\" class=\"button small\">\(uiIcon("trash"))Weboldal lomtárba</button>",
                                  confirm: "Lomtárba helyezed a weboldalt: " + name + "?\nA rá mutató dobozok kép nélkül maradnak; a lomtárból visszaállítható."))
            }
            if let entry {
                items.append(form("rename", entry.path, "<input type=\"text\" name=\"value\" required maxlength=\"180\" value=\"\(escaped(label))\" aria-label=\"Új név · \(escaped(label))\"><button type=\"submit\" class=\"button small\">\(uiIcon("edit"))Átnevezés</button>"))
                items.append(form("trash", entry.path, "<button type=\"submit\" class=\"button small\">\(uiIcon("trash"))Lomtárba</button>",
                                  confirm: "Lomtárba helyezed: " + entry.path.joined(separator: "/") + "?\nA weboldal hivatkozásai nem követik; a lomtárból visszaállítható."))
            }
            return "<details class=\"file-actions\(folder ? " folder-actions" : "")\"><summary class=\"button small\" aria-label=\"Kezelés · \(escaped(label))\" title=\"Kezelés\">\(uiIcon("more"))</summary><div class=\"file-actions-panel panel\">\(items.joined())</div></details>"
        }
        func entries(_ list: [WebContents.Entry]) -> String {
            let folders = list.filter { $0.children != nil }.map { entry in
                let inner = entries(entry.children ?? [])
                // A „⋯” a lenyíló elem előtt (a csukott `<details>` a tartalmát elrejtené), a sor elejére igazítva.
                return "<div class=\"web-entry\">" + actions(entry)
                    + "<details class=\"tree-folder tree-web-folder\" data-web-key=\"\(escaped(reference + "/" + entry.path.joined(separator: "/")))\"\(manage ? " data-web-dir=\"\(escaped(entry.path.joined(separator: "/")))\"" : "")>"
                    + "<summary><span class=\"tree-web-name\">\(uiIcon("folder"))<span>\(escaped(entry.name))</span></span> <small class=\"muted\">(\(entry.count))</small></summary>"
                    + "<div class=\"tree-children\">\(inner.isEmpty ? "<p class=\"muted\">Üres mappa.</p>" : inner)</div></details></div>"
            }
            let files = list.filter { $0.children == nil }.map { entry in
                let link = href + entry.path.map(WebPresentationRequest.encodeAsset).joined(separator: "/")
                let date = entry.modified.map(dates.string(from:)) ?? ""
                return "<li>\(actions(entry))<a class=\"file-name\" href=\"\(link)\" target=\"_blank\" rel=\"noopener\">\(uiIcon("file"))<span>\(escaped(entry.name))</span></a>"
                    + "<small class=\"file-meta file-date muted\">\(escaped(date))</small><small class=\"file-meta file-size muted\">\(escaped(fileSizeText(entry.size)))</small></li>"
            }
            return folders.joined() + (files.isEmpty ? "" : "<ul class=\"file-grid tree-files\(manage ? " with-actions" : "")\">\(files.joined())</ul>")
        }
        let inner = entries(contents.entries)
        let omitted = contents.omitted > 0 ? "<p class=\"muted\">… és még \(contents.omitted) elem (túl sok vagy túl mélyen van).</p>" : ""
        let total = contents.entries.reduce(0) { $0 + 1 + $1.count }
        return "<div class=\"web-entry\" data-web=\"\(escaped(reference))\" data-web-folder=\"\(url)\">" + actions(nil)
            + "<details class=\"tree-folder tree-web\" data-web-key=\"\(escaped(reference))\"\(manage ? " data-web-dir=\"\"" : "")>"
            + "<summary><a href=\"\(href)\" target=\"_blank\" rel=\"noopener\" title=\"A weboldal megnyitása új lapon\">\(uiIcon("website"))<span>\(escaped(name))</span></a> <small class=\"muted\" title=\"\(total) elem\">(\(total))</small></summary>"
            + "<div class=\"tree-children\">\(inner.isEmpty ? "<p class=\"muted\">Üres weboldal.</p>" : inner)\(omitted)</div></details></div>"
    }
    // Feltöltési célpont (ráejtés, sitemap.js): ahol a kérő szerkeszthet.
    func uploadZone(_ list: FolderListing) -> String { session.user != nil && list.access.editable ? " data-upload=\"true\"" : "" }
    // A mappa kezelése (szerkesztési joggal): Új munkalap, Új mappa, Feltöltés – a fejléc alatt, a projekt gombjaival egy
    // sorban (balra; a projekt gombjai jobbra). A hibaüzenetek a sor alá kerülnek.
    func folderTools() -> (buttons: String, errors: String) {
        guard access.editable else { return ("", "") }
        var tools: [String] = [], errors: [String] = []
        let back = mapAddress(folder.folderURL, page: shownPage)
        tools.append(newItemControl(kind: "sheet", label: "Új munkalap", icon: "plus", parent: folder.folderURL, csrf: token(req), back: back, summaryClass: "button small"))
        tools.append(newItemControl(kind: "folder", label: "Új mappa", icon: "folder", parent: folder.folderURL, csrf: token(req), back: back, summaryClass: "button small"))
        // Feltöltés ebbe a mappába – egy gomb mindenre (sitemap.js `.upload-open`, fájlválasztó): a .thnode új lap, a
        // ThinkNodes-csomag (.zip) az importálás ablaka, minden más fájl a mappa fájljai közé; egész mappa ráejtve
        // (a vászon alatti részre vagy a fában egy mappára). Szkript nélkül lenyíló űrlap (fájlok, 12 MiB-ig).
        if session.user != nil { tools.append("""
            <details class="new-item file-upload-item"><summary class="button small upload-open" data-folder="\(escaped(folder.folderURL))">\(uiIcon("upload"))Feltöltés</summary>\
            <form method="post" action="/api/upload-form/\(folder.folderURL)" enctype="multipart/form-data" class="new-item-form panel">\(fileFormFields)\
            <input type="file" name="files" multiple required aria-label="Feltöltendő fájlok">\
            <button type="submit" class="button small primary">\(uiIcon("upload"))Feltöltés</button></form></details>
            """) }
        if !filesFailed.isEmpty { errors.append(filesFailed) }
        if req.query[String.self, at: "err"] == "new" {
            errors.append("<p class=\"error\" role=\"alert\">A létrehozás nem sikerült (érvénytelen név, vagy nincs jogod).</p>")
        }
        switch req.query[String.self, at: "err"] {
        case "up": errors.append("<p class=\"error\" role=\"alert\">A lap feltöltése nem sikerült (nem .thnode munkalapfájl, hibás vagy túl nagy fájl, vagy nincs jogod).</p>")
        case "up-part": errors.append("<p class=\"error\" role=\"alert\">Nem minden lap töltődött fel (nem .thnode munkalapfájl, hibás vagy túl nagy fájl).</p>")
        default: break
        }
        return (tools.joined(), errors.joined())
    }
    func branch(_ node: FolderTree, root: Bool) -> String {
        let list = node.listing, url = list.folder.folderURL
        let sheets = list.sheets.isEmpty ? "" : "<ul class=\"tree-sheets\" data-current-sheet=\"\(url)\">\(list.sheets.map(card).joined())</ul>"
        let fileRows = filesToggle(list, root: root)
        // A mappa prezentációi: mappaként nyithatók (a tartalmuk), a név a weboldalt nyitja.
        let webs: String = root || list.webs.isEmpty ? "" : "<div class=\"tree-webs\">" + list.webs.map { webBranch(list, $0) }.joined() + "</div>"
        let subfolders = node.children.map { branch($0, root: false) }.joined()
        if root {
            // A gyökér: a mappa lapjainak kártyái (a vászon alatt), a prezentációk és a fájlok; a mappa kezelése (Új munkalap,
            // Új mappa, Feltöltés) a projekt gombjainak sorában (`folderTools`), az almappák külön szekcióban (`subfolderTree`).
            // A mappa weboldalai külön, becsukható szekcióban (`websSection`).
            let empty = sheets.isEmpty && list.webs.isEmpty && fileRows.isEmpty ? "<p class=\"muted\">A mappa üres.</p>" : ""
            return sheets + fileRows + empty
        }
        let inner = sheets + webs + fileRows + subfolders
        let count = list.sheets.count
        // Áthelyezés a projekt egy másik mappájába (önmagába, a saját almappájába és a mostani helyére nem).
        func folderMove(target: String, fields: String, list: FolderListing) -> String {
            let parts = list.folder.parts, parent = Array(parts.dropLast())
            let choices = moveTargets.filter { !$0.parts.starts(with: parts) && $0.parts != parent }
            guard !choices.isEmpty else { return "" }
            return "<form method=\"post\" action=\"\(target)\">\(fields)<input type=\"hidden\" name=\"action\" value=\"move-folder\">"
                + moveSelect(choices, label: "Célmappa · " + (list.title ?? list.folder.name))
                + "<button type=\"submit\" class=\"button small\">\(uiIcon("folder"))Áthelyezés</button></form>"
        }
        // Az almappa „⋯” menüje (szkript nélkül is; `/api/folder-form` a szülőmappán, a kártyák helyi menüjében szkripttel
        // ugyanez): feltöltés a mappába (szerkesztési joggal, szkripttel), átnevezés és lomtárba (kezelési joggal).
        var folderActions = ""
        let realMember = session.user != nil && session.user?.role != .guest
        let canUpload = session.user != nil && list.access.editable, canManage = realMember && list.access.manageable
        if canUpload || canManage, let parent = try? WorksheetPath(Array(list.folder.parts.dropLast())) {
            let target = "/api/folder-form/" + parent.folderURL
            let fields = csrfInput(token(req)) + "<input type=\"hidden\" name=\"page\" value=\"\(escaped(folder.folderURL))\"><input type=\"hidden\" name=\"name\" value=\"\(escaped(list.folder.name))\">"
            let name = list.title ?? list.folder.name
            let upload = canUpload ? "<button type=\"button\" class=\"button small upload-open\" data-folder=\"\(escaped(url))\" hidden data-needs-script>\(uiIcon("upload"))Feltöltés a mappába</button>" : ""
            let manage = !canManage ? "" : """
                <form method="post" action="\(target)">\(fields)<input type="hidden" name="action" value="rename-folder"><input type="text" name="value" required maxlength="180" value="\(escaped(name))" aria-label="A mappa új neve"><button type="submit" class="button small">\(uiIcon("edit"))Átnevezés</button></form>\
                \(folderMove(target: target, fields: fields, list: list))<form method="post" action="\(target)" data-confirm="\(escaped("Lomtárba helyezed a mappát a tartalmával együtt: " + name + "?"))">\(fields)<input type="hidden" name="action" value="trash-folder"><button type="submit" class="button small">\(uiIcon("trash"))Mappa lomtárba</button></form>
                """
            folderActions = """
                <details class="file-actions folder-actions"\(canManage ? "" : " data-needs-script hidden")><summary class="button small" aria-label="A mappa műveletei · \(escaped(name))" title="A mappa műveletei">\(uiIcon("more"))</summary><div class="file-actions-panel panel">\(upload)\(manage)</div></details>
                """
        }
        // A mappa sora: a neve, zárójelben a lapok száma (és ha van, a fájloké). A „⋯” menü a lenyíló elem előtt (a csukott
        // `<details>` a tartalmát elrejtené): szkripttel helyi menüként, a mappa sorára jobb gombbal kattintva nyílik.
        return """
            <div class="folder-entry">\(folderActions)<details class="tree-folder" open data-web-key="\(escaped("#folder:" + url))" data-drop-folder="\(url)"\(uploadZone(list))>
              <summary><a href="/\(url)/?map">\(uiIcon("folder"))<span>\(escaped(list.title ?? list.folder.name))</span></a> <small class="muted" title="\(count) lap\(list.files.isEmpty ? "" : ", \(list.files.count) fájl")">(\(count)\(list.files.isEmpty ? "" : " lap, \(list.files.count) fájl"))</small></summary>
              <div class="tree-children">\(inner.isEmpty ? "<p class=\"muted\">Üres mappa.</p>" : inner)</div>
            </details></div>
            """
    }
    let omitted = tree.omitted > 0 ? "<p class=\"muted\">… és még \(tree.omitted) almappa: a saját oldalukon láthatók.</p>" : ""
    // A vászon alatt a mappa lapjainak kártyái (cím nélkül); utána a Fájlok, végül külön szekcióban az almappák fája.
    // `data-drop-folder`: ide húzható egy lap kártyája (sitemap.js, lap áthelyezése); a mappák fájában ugyanígy.
    let treeSection = "<section class=\"sitemap-section sitemap-tree\" id=\"sitemap-tree\" data-sitemap-tree data-drop-folder=\"\(folder.folderURL)\"\(uploadZone(listing))>\(branch(tree, root: true))</section>"
    // A mappa weboldalai: külön, becsukható szekció a lapok és fájlok alatt (a nyitott / csukott állapot az élő frissítés után
    // is megmarad: sitemap.js `data-web-key`). Weboldal nélkül üres, rejtett szekció (az élő frissítés ide teszi az újat).
    let websSection = listing.webs.isEmpty ? "<section class=\"sitemap-section sitemap-webs\" data-sitemap-webs hidden></section>"
        : "<section class=\"sitemap-section sitemap-webs\" data-sitemap-webs><details class=\"section-toggle\" data-web-key=\"#weboldalak\">"
        + "<summary><h2>Weboldalak <small class=\"muted\">(\(listing.webs.count))</small></h2></summary>"
        + "<div class=\"tree-webs\">\(listing.webs.map { webBranch(listing, $0) }.joined())</div></details></section>"
    let subfolders = tree.children.map { branch($0, root: false) }.joined()
    // Becsukható, mint a Weboldalak. Almappa nélkül üres, rejtett szekció: az élő frissítés csak meglévő szekciót cserél, így
    // az utolsó almappa lomtárba tétele után is eltűnik (és egy új almappa megjelenik).
    let foldersSection = subfolders.isEmpty && omitted.isEmpty ? "<section class=\"sitemap-section sitemap-folders\" data-sitemap-folders hidden></section>"
        : "<section class=\"sitemap-section sitemap-folders\" data-sitemap-folders><details class=\"section-toggle\" open data-web-key=\"#mappak\">"
        + "<summary><h2>Mappák <small class=\"muted\">(\(tree.children.count + tree.omitted))</small></h2></summary>\(subfolders)\(omitted)</details></section>"

    // Log: az olvasatlan és a kitűzött ticketek; a link a Log oldalán nyitja meg a ticketet (`#<sorszám>`). A sor ugyanaz a
    // HTML, amit a Log oldala használ (TrackRoutes.swift trackRowHTML): egy helyen készül, a stílusa is közös.
    let logSection: String
    if let log {
        let rows = log.tickets.map { trackRowHTML($0, log.context) }.joined()
        let more = log.more > 0 ? "<p class=\"muted\">… és még \(log.more) bejegyzés a Logban.</p>" : ""
        logSection = """
            <section class="sitemap-section sitemap-log" data-sitemap-log>
              <h2><a class="button small section-button" href="\(folder.logAddress)&amp;from=\(encodeQuery(mapAddress(folder.folderURL)))">\(uiIcon("tag"))Tickets</a> <small class="muted">olvasatlan és kitűzött (\(log.tickets.count)) · összesen (\(log.total))</small></h2>
              \(rows.isEmpty ? "<p class=\"muted\">Nincs olvasatlan vagy kitűzött bejegyzés.</p>" : "<ol class=\"track-list\">\(rows)</ol>")\(more)
            </section>
            """
    } else {
        logSection = ""
    }

    // A projekt összes letölthető fájlja külön oldalon (`/<projekt>/files`): a Files gomb a Feltöltés mellett.
    let fileCount = tree.folders.reduce(0) { $0 + $1.files.count }
    let filesPageLink = folder.filesAddress + "&from=" + encodeQuery(mapAddress(folder.folderURL))
    // Lomtár (a projekt oldalán, szerkesztési joggal, ha nem üres; a Projekt beállítások mellett felugró panel): a törölt
    // fájlok, mappák, lapok és prezentációk eredeti helyükkel, mindegyik mellett Visszaállítás és – kezelési joggal –
    // Végleges törlés (megerősítéssel; szkript nélkül is, a szerver ide irányít vissza).
    var trashBlock = ""
    if !trash.isEmpty {
        let target = "/api/trash-form/" + WorksheetPath.encodeSegment(folder.parts[0])
        let back = shownPage.map { "<input type=\"hidden\" name=\"sheet\" value=\"\(escaped($0))\">" } ?? ""
        let icons = ["web": "website", "folder": "folder"]
        let purgeable = access.manageable && session.user != nil && session.user?.role != .guest
        let items = trash.prefix(40).map { entry in
            let fields = "\(csrfInput(token(req)))\(back)<input type=\"hidden\" name=\"path\" value=\"\(escaped(entry.path))\">"
            let purge = !purgeable ? "" : """
                <form method="post" action="\(target)" data-confirm="\(escaped("Véglegesen törlöd: " + entry.original + "?\nEz nem vonható vissza."))">\(fields)<input type="hidden" name="action" value="purge">\
                <button type="submit" class="button small danger" aria-label="Végleges törlés · \(escaped(entry.original))">\(uiIcon("trash"))Végleges törlés</button></form>
                """
            return """
                <li class="trash-entry"><span class="trash-name">\(uiIcon(icons[entry.kind] ?? "file"))<span>\(escaped(entry.original))</span></span><span class="trash-buttons">\
                <form method="post" action="\(target)">\(fields)<input type="hidden" name="action" value="restore">\
                <button type="submit" class="button small" aria-label="Visszaállítás · \(escaped(entry.original))">\(uiIcon("restore"))Visszaállítás</button></form>\(purge)</span></li>
                """
        }.joined()
        let failed = req.query[String.self, at: "err"] == "bin" ? "<p class=\"error\" role=\"alert\">A művelet nem sikerült (talán már van ilyen nevű elem, vagy nincs jogod).</p>" : ""
        let more = trash.count > 40 ? "<p class=\"muted\">… és még \(trash.count - 40) elem.</p>" : ""
        trashBlock = """
            <details class="file-actions sitemap-trash" id="sitemap-trash"\(queryKeys(req).contains("bin") ? " open" : "")>
              <summary class="button small">\(uiIcon("trash"))Lomtár <small class="muted">(\(trash.count))</small></summary>
              <div class="file-actions-panel panel trash-panel">\(failed)<ul class="trash-list">\(items)</ul>\(more)</div>
            </details>
            """
    }
    // Aki nem tölthet fel, ráejtett fájlnál ezt az okot kapja (sitemap.js).
    let uploadDenied = session.user != nil && access.filesEditable ? ""
        : " data-upload-denied=\"" + escaped(access.editDenial(user: session.user) ?? "Belépés nélkül nem tölthetsz fel fájlt: jelentkezz be.") + "\""

    // Projekt beállítások: a projekt állapota (szkript nélkül is olvasható) és – a projekt gyökerének oldalán, kezelési
    // joggal – a beállító gombok (a kártyák helyi menüjének műveletei: cards.js `data-document-action`). Almappán az állapot
    // és egy link a projekt oldalára. A szerkesztők neve csak annak megy ki, aki kezelheti őket.
    let rule = access.projectRule
    let atRoot = folder.parts.count == 1, controls = atRoot && access.manageable
    // Soronként: kezelőnek balra a gomb és utána az állapot (`[Elrejtés] Látható` – a gomb maga mondja, mire való, külön
    // címke nincs); a többieknek a beállítás neve és az állapota.
    func setting(_ label: String, _ state: String, _ button: String = "") -> String {
        let head = controls && !button.isEmpty ? "<span class=\"setting-control\">\(button)</span>" : "<span class=\"setting-label\">\(label)</span>"
        return "<div class=\"setting-row\" role=\"listitem\">\(head)<span class=\"setting-state\">\(escaped(state))</span></div>"
    }
    // A beállító gombok sima űrlapok (JavaScript nélkül is működnek; a szerver visszairányít ide); szkripttel a
    // sitemap.js újratöltés nélkül küldi el őket, és csak az oldal részeit cseréli.
    let settingsTarget = "/api/document-form/" + WorksheetPath.encodeSegment(folder.parts[0])
    let sheetField = shownPage.map { "<input type=\"hidden\" name=\"sheet\" value=\"\(escaped($0))\">" } ?? ""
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
    // Projekt átnevezése: lenyíló kis űrlap a névvel (a megjelenített név; a mappa neve az ASCII alakja). Szkript nélkül is
    // működik; utána a projekt új címére visz (teljes oldalbetöltéssel: a cím változik).
    let projectTitle = listing.title ?? folder.name
    let renameForm = """
        <details class="setting-password setting-rename"><summary class="button small" data-document-action="rename">\(uiIcon("edit"))Projekt átnevezése</summary>\
        <form method="post" action="\(settingsTarget)" class="setting-password-form" data-full-submit>\(csrfInput(token(req)))<input type="hidden" name="action" value="rename">\
        <input type="text" name="value" required maxlength="180" value="\(escaped(projectTitle))" aria-label="A projekt új neve">\
        <button type="submit" class="button small primary">\(uiIcon("save"))Mentés</button></form></details>
        """
    let isPublic = rule.guestReadable == true
    var rows = [
        setting("Név", projectTitle, renameForm),
        setting("Láthatóság", isPublic ? "Nyilvános: belépés nélkül is olvasható" : "Belső: csak a tagok látják",
                isPublic ? action("Belső mód", "mode", "internal", icon: "folder") : action("Nyilvános mód", "mode", "public", icon: "butterfly")),
        setting("Jelszó", access.protectedByPassword ? "Jelszóval védett" : "Nincs jelszó",
                access.protectedByPassword ? action("Jelszó feloldása", "password", "", icon: "unlock") : passwordForm),
        // A Projekt beállításokban a zárolás az egész projektre szól (minden lapja): a felirat ezt mondja.
        setting("Szerkesztés", access.frozen ? "A projekt zárolva (minden lapját csak a tulajdonos és az admin szerkesztheti)" : "Szabad",
                action(access.frozen ? "Projekt feloldása" : "Projekt zárolása", "freeze", icon: "hand")),
        setting("Főoldalon", access.hidden ? "Rejtett a főoldalon" : "Látható a főoldalon",
                action(access.hidden ? "Megjelenítés" : "Elrejtés", "hide", icon: "eye")),
    ]
    // Főoldali rögzítés: a gomb csak a projekt létrehozójának és az adminnak (a többieknek az állapota).
    rows.append(setting("Rögzítés", rule.pinned == true ? "Elöl rögzítve a főoldalon" : "Nincs rögzítve",
                        access.invitable ? action(rule.pinned == true ? "Rögzítés feloldása" : "Rögzítés elöl", "pin", icon: "pin") : ""))
    // Külső AI (MCP) hozzáférése: a projekt létrehozója és az admin kapcsolja; a többieknek az állapota.
    rows.append(setting("AI-hozzáférés", rule.mcpOff == true ? "Kikapcsolva: külső AI (MCP) nem éri el a projektet" : "Bekapcsolva: külső AI (MCP) a felhasználó tokenjével, az ő jogaival éri el",
                        access.invitable ? action(rule.mcpOff == true ? "AI-hozzáférés bekapcsolása" : "AI-hozzáférés kikapcsolása", "ai", icon: "code") : ""))
    // Szerveres .web-raszterezés (ServerRaster.swift): csak az Admin kapcsolhatja; a többieknek az állapota.
    rows.append(setting("Szerveres kép", rule.serverRaster == true ? "A .web képek a szerveren készülnek (ha az Admin panelen be van kapcsolva)" : "A .web képek a böngészőben készülnek",
                        session.user?.role == .admin ? action(rule.serverRaster == true ? "Szerveres kép tiltása" : "Szerveres kép engedélyezése", "raster", icon: "code") : ""))
    // Mit tehetnek a projekt weboldalai (WebPermission): csak az Admin állíthatja, a többieknek az állapota.
    let webFields = csrfInput(token(req)) + sheetField + "<input type=\"hidden\" name=\"action\" value=\"scripts\">"
    rows.append(setting("Weboldalak", webPermissionSummary(rule.webPermissions), session.user?.role != .admin ? "" :
        "<div class=\"permission-setting\">" + webPermissionPresets(rule.webPermissions, action: settingsTarget, fields: webFields, label: "Weboldalak engedélyei")
            + "<details class=\"permission-details\"><summary>Részletes beállítás</summary>"
            + webPermissionDetails(rule.webPermissions, action: settingsTarget, fields: webFields) + "</details></div>"))
    // A projekt képe (a főoldal és a Fiókom kártyáján): automatikus (a főlap bélyegképe) vagy a projekt mappájának egy
    // képe, amelyből a szerver a bélyegkép méretére átméretezett önálló másolatot készít (a forrás utána törölhető).
    // Lenyíló kis űrlap: a képek listája és Mentés; az „Automatikus” visszaáll a főlap képére.
    let pictureOptions = (["<option value=\"\">Automatikus (a főlap képe)</option>"]
        + picture.sources.map { "<option value=\"\(escaped($0))\">\(escaped($0))</option>" }).joined()
    let pictureForm = """
        <details class="setting-password setting-picture"><summary class="button small" data-document-action="picture">\(uiIcon("camera"))Projekt képe</summary>\
        <form method="post" action="\(settingsTarget)" class="setting-password-form">\(csrfInput(token(req)))\(sheetField)<input type="hidden" name="action" value="picture">\
        <select name="value" aria-label="A projekt képe">\(pictureOptions)</select>\
        <button type="submit" class="button small primary">\(uiIcon("save"))Mentés</button></form>\
        \(picture.sources.isEmpty ? "<p class=\"muted setting-hint\">A projekt mappájában nincs kép (PNG, JPEG, GIF, SVG).</p>" : "")</details>
        """
    rows.append(setting("Projekt képe", picture.current == nil ? "Automatikus (a főlap képe)" : "Saját kép", pictureForm))
    // A projekt törlése: a gyökér lomtárába kerül (a főoldal Törölt projektek része, illetve az admin állítja vissza vagy
    // törli véglegesen); megerősítéssel, utána a főoldal jön.
    let deleteForm = """
        <form method="post" action="\(settingsTarget)" class="setting-form" data-full-submit data-confirm="\(escaped("Törlöd a projektet: " + projectTitle + "?\nA projekt minden lapja, mappája és fájlja a lomtárba kerül; onnan az adminisztrátor állíthatja vissza."))">\
        \(csrfInput(token(req)))<input type="hidden" name="action" value="delete"><button type="submit" class="button small danger" data-document-action="delete">\(uiIcon("trash"))Projekt törlése</button></form>
        """
    if access.manageable && session.user != nil && session.user?.role != .guest { rows.append(setting("Törlés", "A projekt a lomtárba kerül", deleteForm)) }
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
        let open = queryKeys(req).contains("team")
        // Az előző művelet eredménye (`?team=+név`, `-név`, hibánál `!név`); a szöveg rögzített, csak a név jön a címből.
        let notice = req.query[String.self, at: "team"].flatMap { value -> String? in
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
    // Szkript nélkül lenyíló űrlap (a válasz maga a fájl); szkripttel a gombra a megszokott ablak nyílik (cards.js, package.js).
    let locked = access.protectedByPassword
    let packageFailed = req.query[String.self, at: "err"] == "pack"
        ? "<p class=\"error\" role=\"alert\">A csomag nem készült el (a csomagjelszó legalább 12 karakter, a kettő egyezzen\(locked ? "; jelszavas projektnél kötelező" : "")).</p>" : ""
    let download = access.manageable && realUser ? """
        <div class="sitemap-actions sitemap-download">\(packageFailed)<details class="setting-password package-export-form"\(packageFailed.isEmpty ? "" : " open")>\
        <summary class="button small" data-package-export>\(uiIcon("download"))Projekt letöltése (.zip)</summary>\
        <form method="post" action="/api/package/export-form/\(folder.folderURL)" class="setting-password-form package-form" data-full-submit>\(csrfInput(token(req)))\
        <fieldset><legend>Tartalom</legend><label><input type="radio" name="scope" value="tree" checked> A lap az allapjaival</label>\
        <label><input type="radio" name="scope" value="sheet"> Csak ez a lap</label></fieldset>\
        <label><input type="checkbox" name="versions" value="true"> Mentett állapotok (.version) is</label>\
        <fieldset><legend>Más lapok fájljai</legend><label><input type="radio" name="external" value="keep" checked> Hivatkozás marad</label>\
        <label><input type="radio" name="external" value="copy"> Bemásolás a csomagba</label></fieldset>\
        <label title="A ZIP gyökerébe szerver nélkül is megnyitható áttekintő oldal kerül: a mappák fája, minden lap képével és minden fájllal."><input type="checkbox" name="navigation" value="true" checked> Navigációs oldal (HTML) és a lapok képei</label>\
        <label>Csomagjelszó\(locked ? " (jelszavas projektnél kötelező)" : " (nem kötelező)") <input type="password" name="password" autocomplete="new-password" minlength="12"\(locked ? " required" : "")></label>\
        <label>Csomagjelszó újra <input type="password" name="again" autocomplete="new-password"></label>\
        <button type="submit" class="button small primary">\(uiIcon("download"))Letöltés</button></form></details></div>
        """ : ""
    if !atRoot { actions.append(buttonLink(mapAddress(WorksheetPath.encodeSegment(folder.parts[0])) + "&tab=set", "A projekt beállításai", symbol: "settings", classes: "button small")) }
    // A kártyák menüjének és a gomboknak a mappa (illetve a mutatott lap) adatai; a szerkesztők neve csak a kezelőnek megy ki.
    let document = "<a hidden data-current-document data-title=\"\(escaped(listing.title ?? current?.worksheet.title ?? folder.name))\" data-scope=\"\(atRoot ? "project" : "sheet")\" data-main=\"true\" \(access.manageable ? editorMembership(access) : "") \(menuState(access.sheetRule)) data-manage=\"\(access.manageable)\" data-path=\"\(current?.path.url ?? folder.folderURL)\" href=\"\(current?.path.address ?? folder.folderAddress)\">Mappa</a>"
    // Projekt beállítások: felugró ablakban, csak bejelentkezett szerkesztőknek. Fölül az összesítő (lapok, mappák, fájlok,
    // létrehozás, utolsó szerkesztés), alatta a beállítások. Szkript nélkül a gomb a `?panel=settings` címre visz, ahol az
    // ablak nyitva jön; a beállító űrlapok ide irányítanak vissza (account.js teszi modálissá, sitemap.js veszi le a címről).
    var settingsButton = "", settingsDialog = ""
    if realUser && access.editable {
        let panelOpen = req.query[String.self, at: "tab"] == "set"
        let closeAddress = mapAddress(folder.folderURL, page: shownPage)
        let openAddress = closeAddress + "&tab=set"
        let sheetCount = tree.folders.reduce(0) { $0 + $1.sheets.count }
        let folderCount = tree.folders.count - 1 + tree.omitted
        let infoDates = DateFormatter()
        infoDates.locale = Locale(identifier: "hu_HU")
        infoDates.dateFormat = "yyyy. MM. dd. HH:mm"
        func fact(_ label: String, _ value: String) -> String { "<div><dt>\(label)</dt><dd>\(escaped(value))</dd></div>" }
        let summary = atRoot ? """
            <dl class="project-facts">\(fact("Munkalap", "\(sheetCount)"))\(fact("Mappa", "\(folderCount)"))\(fact("Fájl", "\(fileCount)"))\
            \(fact("Létrehozva", projectDates.created.map(infoDates.string(from:)) ?? "—"))\(fact("Utoljára szerkesztve", projectDates.edited.map(infoDates.string(from:)) ?? "—"))</dl>
            """ : ""
        let error = req.query[String.self, at: "err"] == "set" ? "<p class=\"error\" role=\"alert\">A beállítás nem sikerült.</p>" : ""
        let dialog = atRoot ? """
            <dialog class="panel account-dialog settings-dialog" id="project-settings" aria-labelledby="project-settings-title"\(panelOpen ? " open" : "")>
              <header class="account-dialog-head panel-head"><a class="panel-close" href="\(escaped(closeAddress))" data-dialog-close aria-label="Bezárás" title="Bezárás (Esc)">\(uiIcon("close"))</a>\
            <h2 id="project-settings-title">Projekt beállítások</h2></header>
              \(summary)
              \(error)
              <div class="setting-list\(controls ? " with-controls" : "")" role="list">\(rows.joined())</div>
              \(editorManager)
              \(download)
            </dialog>
            """ : ""
        let opener = atRoot ? openAddress : mapAddress(WorksheetPath.encodeSegment(folder.parts[0])) + "&tab=set"
        settingsButton = "<a class=\"button small settings-open\" href=\"\(escaped(opener))\"\(atRoot ? " data-dialog=\"project-settings\"" : "")>\(uiIcon("settings"))Projekt beállítások</a>"
        settingsDialog = dialog
    }
    // Files (a projekt letölthető fájljai, mindenkinek, aki olvassa): balra, a mappa kezelése (Feltöltés) mellett; jobbra a
    // projekt gombjai: Projekt beállítások (szerkesztőnek), Lomtár (a projekt oldalán, ha nem üres).
    let filesButton = buttonLink(filesPageLink, "Files" + (fileCount > 0 ? " (\(fileCount))" : ""), symbol: "download", classes: "button small files-all")
    // Aki nem szerkesztheti a projektet (csak olvasó tag, vendég), az a Projekt beállítások helyett a projekt állapotát
    // látja: nyilvános / belső, zárolt, jelszóval védett.
    var stateNote = ""
    if !access.editable {
        let projectRule = access.projectRule
        var states = [projectRule.guestReadable == true ? "Nyilvános" : "Belső"]
        if access.frozen { states.append("Szerkesztés zárolva") }
        if access.protectedByPassword { states.append("Jelszóval védett") }
        stateNote = "<span class=\"project-state muted\" data-project-state>\(uiIcon(projectRule.guestReadable == true ? "butterfly" : "folder"))\(escaped(states.joined(separator: " · ")))</span>"
    }
    // Egy sorban: balra a mappa kezelése (Új munkalap, Új mappa, Feltöltés) és a Files, jobbra igazítva a projekt gombjai.
    let tools = folderTools()
    let settingsSection = """
        <section class="sitemap-section sitemap-settings" id="sitemap-settings" data-sitemap-settings>
          <div class="sitemap-toolbar"><div class="sitemap-actions folder-tools" data-current-sheet="\(folder.folderURL)">\(tools.buttons)\(filesButton)</div>\
        <div class="sitemap-actions project-buttons">\(stateNote)\(settingsButton)\(trashBlock)</div></div>
          \(tools.errors)
          \(settingsDialog)
        </section>
        """

    // Csevegés (a jobb sáv tetején, alatta a Log): a projekt csevegésének legutóbbi üzenetei és egy űrlap. Szkript nélkül sima űrlap (a
    // szerver visszairányít ide); szkripttel a sitemap.js helyben küldi, és új üzenetnél az oldal élő frissítése hozza.
    var chatSection = ""
    if let chat, let me = session.user?.name {
        chatSection = sitemapChatSection(chat, me: me, sheet: shownPage, csrf: token(req),
                                         failed: req.query[String.self, at: "err"] == "chat", from: mapAddress(folder.folderURL, page: shownPage))
    }

    // Fel: a szülőmappa oldaltérképe – a közös fejlécben (Pages.swift siteHeader `up`), mint minden oldalon.
    let parentFolder = folder.parts.count > 1 ? mapAddress(folder.parts.dropLast().map(WorksheetPath.encodeSegment).joined(separator: "/")) : nil
    return htmlPage(title: folder.name, body: """
        \(siteHeader(path: folder.folderURL, project: folder.name, user: session.user, csrf: session.csrf, canEdit: access.editable, up: parentFolder, labels: labels))
        <script type="module" src="/sitemap.js?v=42"></script>
        <script type="module" src="/account.js?v=5"></script>
        <main class="shell sitemap" id="sitemap" data-csrf="\(token(req))" data-folder="\(folder.folderURL)" data-editable="\(access.editable)" data-manage="\(access.manageable)" data-member="\(session.user != nil)"\(uploadDenied)>
          \(document)
          <div class="sitemap-columns">
            <div class="sitemap-side">\(settingsSection)\(treeSection)\(websSection)\(foldersSection)</div>
            <div class="sitemap-main">\(chatSection)\(logSection)</div>
          </div>
          \(movePicker ? "<template id=\"move-targets\">" + moveOptions(moveTargets, excluding: nil) + "</template>" : "")
        </main>
        """, updates: updates, social: social)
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
    // A letöltött .thnode fájl olvasható (formázott); az API-válasz tömör, mert azt csak a szerkesztő olvassa.
    encoder.outputFormatting = filename == nil ? [.withoutEscapingSlashes] : [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    let json = String(decoding: try encoder.encode(worksheet), as: UTF8.self) + "\n"
    let result = response(json, type: "application/json; charset=utf-8", filename: filename)
    result.headers.replaceOrAdd(name: .eTag, value: etag(worksheet.revision))
    return result
}

/// A lap jele a címe előtt: a mappa főlapjánál ⦿, a többinél • (a fában, a lapkártyákon és a lap címében; a főoldalon nem).
private func sheetMark(_ main: Bool) -> String {
    "<span class=\"sheet-mark\"\(main ? " title=\"Főlap\"" : " aria-hidden=\"true\"")>\(main ? "⦿" : "•") </span>"
}

/// Szkript nélküli projektimport (sima űrlap, egy kérésben) legnagyobb mérete; nagyobb csomag a szkriptes, darabolt
/// feltöltéssel megy.
let plainImportLimit = 100 * 1024 * 1024

/// A bélyegkép keretének magassága (16 : 10): egy `viewBox`-os SVG adja, mint az oldaltérkép keretén (a Safari rácsban
/// az `aspect-ratio`-s magasságot a sor méretezésekor nem mindig veszi figyelembe; a stílus-attribútumot a CSP tiltja).
private let frameSizer = "<svg class=\"frame-sizer\" aria-hidden=\"true\" viewBox=\"0 0 16 10\"></svg>"

/// A lap bélyegképe kártyán (PreviewRaster: minden laphoz egy, 16 : 10, fix méret): a főoldal, az oldaltérkép, a Fiókom
/// és a mappalista kártyái mind ezt használják. Zárt lapnál felirat a kép helyett.
/// `stamp` (a bélyegkép fájlideje, WorksheetStore.thumbnailStamp; ha még nincs kép, a `revision`): a kép címének
/// változata – csak az elkészült új kép után változik, a böngésző akkor kéri újra. A lap mentése magában nem változtatja:
/// a kép csak akkor készül újra, ha a lapon már senki nincs bent. `picture`: a projekt saját képének ideje (a projektkártyán
/// a főlap bélyegképe helyett ez látszik).
/// `badge`: a képen, jobb alul (a főoldalon a projekt Log-jelvénye).
private func thumbnailFrame(_ path: WorksheetPath, revision: Int, stamp: Int = 0, locked: Bool = false, picture: Date? = nil, badge: String = "") -> String {
    let source = picture.map { "/api/project-picture/\(WorksheetPath.encodeSegment(path.parts[0]))?v=\(Int($0.timeIntervalSince1970))" }
        ?? "/api/thumbnail/\(path.url)?v=\(stamp == 0 ? "r\(revision)" : String(stamp))"
    let content = locked ? "<span class=\"locked-preview\">Jelszó szükséges</span>"
        : "<img loading=\"lazy\" alt=\"\" width=\"\(PreviewRaster.width)\" height=\"\(PreviewRaster.height)\" src=\"\(source)\">"
    return "<span class=\"preview-frame\">\(frameSizer)\(content)\(badge)</span>"
}

private struct ProjectCard: Sendable {
    let path: WorksheetPath
    let worksheet: Worksheet
    let access: DocumentAccess
    /// A projekt legutóbb módosított lapjának ideje.
    let edited: Date?
    /// A projekt saját képének ideje (Projekt beállítások); nil: a főlap bélyegképe.
    let picture: Date?
    /// A főlap bélyegképének változata (WorksheetStore.thumbnailStamp).
    let thumbnail: Int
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

private func projectBadges(_ access: DocumentAccess) -> String {
    let states = [(access.projectRule.pinned == true, "pin", "Rögzítve elöl"), (access.protectedByPassword, "lock", "Jelszóval védett"), (access.hidden, "eye", "Rejtett"),
                  (access.frozen, "hand", "Zárolt szerkesztés"), (access.projectRule.guestReadable == true, "butterfly", "Nyilvános")]
    return states.filter { $0.0 }.map { _, icon, label in
        "<span role=\"img\" aria-label=\"\(label)\" title=\"\(label)\">\(uiIcon(icon))</span>"
    }.joined()
}

private func indexPage(_ items: [ProjectCard], folders: [(path: WorksheetPath, access: DocumentAccess, count: Int)] = [],
                       session: SessionInfo, dataFolder: String, updates: PageUpdates.Subscription, social: SocialMeta? = nil, createFailed: Bool = false) -> Response {
    // Rögzített projektek elöl (a projekt beállítása, mindenkinek; a Log rögzített ticketjeihez hasonlóan), a sorrend
    // egyébként változatlan – a mappakártyák a lapos projektek után, szintén a rögzítettek elöl.
    func pinnedFirst<T>(_ list: [T], _ pinned: (T) -> Bool) -> [T] { list.filter(pinned) + list.filter { !pinned($0) } }
    let items = pinnedFirst(items) { $0.access.projectRule.pinned == true }
    let folders = pinnedFirst(folders) { $0.access.projectRule.pinned == true }
    // Kártya (mint a Fiókom oldalon): fent a projekt neve, alatta a főlap bélyegképe, alatta tömören az utolsó szerkesztés
    // ideje és a létrehozó (elöl, kiemelve), utána a szerkesztők. A jelvények (rögzítve, jelszó stb.) a név sorában.
    let times = DateFormatter(), dates = DateFormatter()
    times.locale = Locale(identifier: "hu_HU")
    times.dateFormat = "MMM d. HH:mm"
    dates.locale = times.locale
    dates.dateFormat = "y. MMM d."
    let year = Calendar.current.component(.year, from: Date())
    func facts(_ access: DocumentAccess, creator: String?, edited: Date?) -> String {
        let owner = access.projectRule.owner ?? creator
        let editors = access.editorNames.filter { $0 != owner }.map(escaped)
        let people = ((owner.map { ["<strong>\(escaped($0))</strong>"] } ?? []) + editors).joined(separator: ", ")
        let when = edited.map { date in
            let text = Calendar.current.component(.year, from: date) == year ? times.string(from: date) : dates.string(from: date)
            return "<span title=\"Utolsó szerkesztés\">\(uiIcon("clock"))<time datetime=\"\(ISO8601DateFormatter().string(from: date))\">\(text)</time></span>"
        } ?? ""
        return "<span class=\"card-facts\">\(when)\(people.isEmpty ? "" : "<span title=\"Létrehozó és szerkesztők\">\(uiIcon("users"))<span>\(people)</span></span>")</span>"
    }
    // A név után zárójelben a projekt munkalapjainak száma; a Log-jelvény (olvasatlan bejegyzések) a képen, jobb alul.
    func heading(_ title: String, _ access: DocumentAccess, sheets: Int?) -> String {
        let count = sheets.map { " <span class=\"card-count\">(\($0))</span>" } ?? ""
        return "<strong class=\"card-title\"><span class=\"card-name\"><span aria-hidden=\"true\">• </span>\(escaped(title))\(count)</span><span class=\"project-badges\">\(projectBadges(access))</span></strong>"
    }
    let folderCards = folders.map { item in
        """
        <a class="sub-preview preview-link home-card" data-scope="project" \(editorMembership(item.access)) \(menuState(item.access.projectRule)) data-manage="\(item.access.manageable)" data-path="\(item.path.url)" data-path="\(item.path.folderURL)" href="\(item.path.folderAddress)?map">
          \(heading(item.path.name, item.access, sheets: item.count))
          <span class="preview-frame folder-preview">\(frameSizer)\(uiIcon("folder"))</span>
          \(facts(item.access, creator: nil, edited: nil))
        </a>
        """
    }
    let cards = items.map { item in
        """
        <a class="sub-preview preview-link home-card" data-scope="project" data-title="\(escaped(item.title))" \(editorMembership(item.access)) \(menuState(item.access.projectRule)) data-manage="\(item.access.manageable)" data-revision="\(item.worksheet.revision)" href="\(item.path.folderAddress)?map">
          \(heading(item.title, item.access, sheets: item.access.readable ? item.count + 1 : nil))
          \(thumbnailFrame(item.path, revision: item.worksheet.revision, stamp: item.thumbnail, locked: !item.access.readable || item.access.locked, picture: item.picture,
                          badge: session.user != nil && item.access.readable ? "<span class=\"log-badge\" data-log-badge=\"\(escaped(item.path.parts[0]))\" hidden></span>" : ""))
          \(facts(item.access, creator: item.worksheet.creator, edited: item.edited))
        </a>
        """
    }.joined() + folderCards.joined()
    let create = session.user == nil || session.user?.role == .guest ? "" : newItemControl(kind: "project", label: "Új projekt", icon: "plus", parent: nil, csrf: session.csrf ?? "", back: "/", summaryClass: "panel sub-preview")
        + (createFailed ? "<p class=\"error\" role=\"alert\">A projekt nem jött létre (érvénytelen név, vagy nincs jogod).</p>" : "") + "<button type=\"button\" class=\"panel sub-preview import-package\" hidden>\(uiIcon("download"))Projekt importálása (.zip)</button>"
            + "<noscript><form class=\"panel sub-preview import-package-plain stack\" method=\"post\" action=\"/api/package/import-form\" enctype=\"multipart/form-data\">\(csrfInput(session.csrf ?? ""))<strong>Projekt importálása (.zip)</strong><input type=\"file\" name=\"file\" accept=\".zip,application/zip\" required aria-label=\"Projektcsomag (.zip)\"><small class=\"muted\">Szkript nélkül legfeljebb \(plainImportLimit / 1_048_576) MB.</small><button class=\"button\" type=\"submit\">Feltöltés</button></form></noscript>"
    // Vendég (nincs bejelentkezve, vagy vendég szerepkör): miért nem lát minden projektet, és miért nincs létrehozás.
    let guestNotice = session.user == nil || session.user?.role == .guest
        ? "<p class=\"guest-notice\" role=\"note\">\(uiIcon("butterfly"))<span>Projektek létrehozásához és szerkesztéséhez be kell jelentkezni. Jelenleg csak a szerkesztők által publikusra állított projektek láthatók.</span></p>" : ""
    let openProject = """
        <form class="header-open" method="get" action="/open"><input aria-label="Munkalap útvonala" name="path" placeholder="Munkalap útvonala" required><button class="\(headerButtonClass)" aria-label="Megnyitás">\(uiIcon("folder"))</button></form>
        """
    return htmlPage(title: "Munkalapok", body: """
        \(siteHeader(user: session.user, csrf: session.csrf, actions: buttonLink("/utmutato.html", "Útmutató", symbol: "file", classes: headerButtonClass), centerAction: openProject))
        <main class="shell">
          <script type="module" src="/cards.js?v=7"></script>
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
    var shown = Set<String>(), downloads: [String: String] = [:]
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
        let digest = SHA256.hash(data: Data(buffer: body)).map { String(format: "%02x", $0) }.joined()
        if download.isEmpty { shown.insert(digest) } else { downloads[escapedAddress] = digest }
    }
    // A képdoboz képe és a fájlnév letöltési linkje ugyanaz a fájl: a letöltési link ilyenkor nem ágyazza be másodszor
    // (p300: 18 MB helyett a fele), hanem a szerver teljes címére mutat; a kép a fájlban van.
    // Ha a szerver címe nem ismert (nincs Host fejléc), marad a beágyazás.
    let origin = WebAsset.origin(of: req)
    if let origin {
        for (address, digest) in downloads where shown.contains(digest) { embedded[address] = (origin + address, "") }
    }
    guard !embedded.isEmpty else { return result }
    // Egy menetben: a találatok közti szöveg változatlanul, a beágyazott címek helyén a data URL (href-nél a letöltési névvel).
    var output = ""
    output.reserveCapacity(source.length + embedded.values.reduce(0) { $0 + $1.data.utf8.count })
    var position = 0
    // Ugyanaz a letöltés több helyen (a dokumentumdoboz fájlneve és Letöltés gombja): csak az első helyen beágyazva, a
    // többi a szerver címére mutat (különben a fájl kétszer kerülne a kimenetbe).
    var placed = Set<String>()
    for match in matches {
        let address = source.substring(with: match.range(at: 2))
        guard var item = embedded[address] else { continue }
        output += source.substring(with: NSRange(location: position, length: match.range.location - position))
        let attribute = source.substring(with: match.range(at: 1))
        if downloads[address] != nil, item.data.hasPrefix("data:"), let origin, !placed.insert(address).inserted { item = (origin + address, "") }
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

private func configureAdmin(_ app: any RoutesBuilder, store: WorksheetStore, live: Collaboration, google: Bool, mcp: McpAccess,
                            googleSignIn: GoogleSignIn? = nil) {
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
        guard var user = identity.user, let csrf = identity.csrf else { return redirect("/login?next=/admin") }
        guard user.role == .admin else { throw Abort(.forbidden) }
        // A megnyitás olvasottá teszi a JavaScript-kérelmeket: a fejléc jelvénye (már ezen a lapon is) csak az újakat számolja.
        try store.markAdminSeen(user.name)
        let messages = try store.adminMessages(for: user.name)
        user.adminMessages = messages.reduce(0) { $0 + $1.count }
        let settings = try store.settings()
        let raster = (ServerRaster.shared.status(), try await req.application.threadPool.runIfActive { store.rasterProjects() })
        return adminPage(users: users, settings: settings, requests: try store.accessRequests(),
                         messages: messages, webApprovals: store.webScripts.pending(),
                         disk: store.alerts.disk(), saveFailures: store.alerts.saveFailures,
                         deleted: store.deletedProjects(), user: user, csrf: csrf,
                         dataDirectoryPath: store.dataDirectoryPath, google: google, updates: updates,
                         restoreFailure: req.query[String.self, at: "restore"].map { (id: $0, taken: req.query[String.self, at: "err"] == "taken",
                                                                                         name: req.query[String.self, at: "name"] ?? "") },
                         raster: raster, tokens: mcp.all, tokensRevoked: req.query[Int.self, at: "tokens"],
                         mcp: (mcp.enabled, req.query[String.self, at: "mcp"]),
                         presence: adminPresence(live: live, store: store),
                         photoChecked: Dictionary(uniqueKeysWithValues: users.compactMap { account in store.photoChecked(of: account.name).map { (account.name, $0) } }))
    }

    // Az admin Felhasználók jelenléti cellái egy darabban (adminPresence): az admin-presence.js a `presence` csatorna
    // változásakor kéri le (látható fülön), és soronként cseréli őket.
    app.get("admin", "presence") { req async throws -> Response in
        _ = try requireAdmin(req, store: store)
        let section = try await req.application.threadPool.runIfActive { adminPresenceSection(live: live, store: store) }
        let response = Response(status: .ok, body: .init(string: section))
        response.headers.replaceOrAdd(name: .contentType, value: "text/html; charset=utf-8")
        response.headers.replaceOrAdd(name: .cacheControl, value: "no-store")
        return response
    }

    // AI-tokenek (MCP) visszavonása a Felhasználók szekcióból: a kijelöltek egy menetben, bármelyik felhasználóé.
    app.post("admin", "mcp-tokens") { req -> Response in
        struct Form: Content { var csrf: String; var tokens: [String]? }
        _ = try requireAdmin(req, store: store)
        let form = try req.content.decode(Form.self)
        try verify(req, token: form.csrf)
        let removed = try mcp.revoke(ids: Set(form.tokens ?? []))
        return redirect("/admin?tokens=\(removed)#users")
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
        live.signedIn(user.name)
        live.accountChanged()
        return redirect("/admin")
    }

    // Szerveres raszterezés: a kapcsoló és a projektenkénti engedély (csak Admin).
    app.post("admin", "raster") { req -> Response in
        struct Form: Content { var enabled: String?; var processes: Int?; var queue: Int?; var csrf: String }
        _ = try requireAdmin(req, store: store)
        let form = try req.content.decode(Form.self)
        try verify(req, token: form.csrf)
        try store.setServerRaster(form.enabled == "on", processes: form.processes, queue: form.queue)
        live.accountChanged()
        return redirect("/admin#project-permissions")
    }
    app.post("admin", "raster", "project") { req async throws -> Response in
        struct Form: Content { var project: String; var csrf: String }
        let identity = try requireAdmin(req, store: store)
        let admin = try identity.editor()
        let form = try req.content.decode(Form.self)
        try verify(req, token: form.csrf)
        _ = try await req.application.threadPool.runIfActive {
            try store.manage(WorksheetPath([form.project]), operation: DocumentAction(scope: "project", action: "raster"), user: admin, unlocks: identity.unlocks)
        }
        live.accountChanged()
        return redirect("/admin#project-permissions")
    }

    // A projekt minden .web oldalának JavaScriptje és külső elérése egy engedéllyel (WebScripts).
    app.post("admin", "scripts", "project") { req async throws -> Response in
        struct Form: Content { var project: String; var csrf: String }
        let identity = try requireAdmin(req, store: store)
        let admin = try identity.editor()
        let form = try req.content.decode(Form.self)
        try verify(req, token: form.csrf)
        let path = try WorksheetPath([form.project]), names = try webPermissionNames(req)
        _ = try await req.application.threadPool.runIfActive {
            try store.manage(path, operation: DocumentAction(scope: "project", action: "scripts", value: names), user: admin, unlocks: identity.unlocks)
        }
        await webPermissionsChanged(form.project, store: store, live: live)
        live.accountChanged()
        return redirect("/admin#project-permissions")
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
        // Jóváhagyáskor a kérelem Google-profilképe (ha volt) azonnal az új fiók avatarja lesz (a háttérben letöltve).
        let approved = try await req.application.threadPool.runIfActive { () throws -> (name: String, picture: String)? in
            switch form.action {
            case "approve":
                guard let name = form.name, let role = form.role else { throw Abort(.badRequest) }
                return try store.approveAccess(email: form.email, name: name, role: role).map { (name, $0) }
            case "reject": try store.rejectAccess(email: form.email)
            case "forget": try store.forgetRejectedAccess(email: form.email)
            default: throw Abort(.badRequest)
            }
            return nil
        }
        if let approved, let googleSignIn { googlePhotoAfterSignIn(req, name: approved.name, picture: approved.picture, google: googleSignIn, store: store, live: live) }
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
        live.logins.forget(form.name)
        live.accountChanged()
        return redirect("/admin")
    }

    // Törölt projektek (a gyökér lomtára): visszaállítás, végleges törlés, ürítés.
    app.post("admin", "save-failures", "clear") { req async throws -> Response in
        struct Form: Content { var csrf: String }
        _ = try requireAdmin(req, store: store)
        try verify(req, token: try req.content.decode(Form.self).csrf)
        store.alerts.clearSaveFailures()
        return redirect("/admin")
    }

    app.post("admin", "trash") { req async throws -> Response in
        struct Form: Content { var id: String?; var action: String; var confirm: String?; var name: String?; var csrf: String }
        _ = try requireAdmin(req, store: store)
        let form = try req.content.decode(Form.self)
        try verify(req, token: form.csrf)
        // Végleges törlés csak a „Végleg” jelölőnégyzettel (a gombot a kliens addig tiltja).
        guard form.action == "restore" || form.confirm == "on" else {
            throw Abort(.badRequest, reason: "A végleges törléshez be kell jelölni a „Végleg” négyzetet.")
        }
        let restored: WorksheetPath?
        do {
          restored = try await req.application.threadPool.runIfActive { () -> WorksheetPath? in
            switch form.action {
            case "restore":
                guard let id = form.id else { throw Abort(.badRequest) }
                // Új név (nem kötelező): ha az eredeti közben foglalt lett, vagy más néven kell vissza.
                let name = form.name?.trimmingCharacters(in: .whitespaces)
                return try store.restoreProject(id, as: name?.isEmpty == false ? name : nil)
            case "purge":
                guard let id = form.id else { throw Abort(.badRequest) }
                try store.purgeDeletedProjects(id)
            case "empty": try store.purgeDeletedProjects()
            default: throw Abort(.badRequest)
            }
            return nil
          }
        } catch let error as any AbortError where form.action == "restore" && error.status != .internalServerError {
            // Sikertelen visszaállítás (foglalt vagy érvénytelen név): vissza az admin oldalra, a projekt sorában az okkal, a
            // beírt névvel kitöltve – nem hibaoldal.
            var query = "?restore=" + encodeQuery(form.id ?? "") + "&err=" + (error.status == .conflict ? "taken" : "name")
            if let name = form.name, !name.isEmpty { query += "&name=" + encodeQuery(name) }
            return redirect("/admin" + query + "#deleted-projects")
        }
        if let restored { live.pages.publish(.structure, at: restored) }
        live.accountChanged()
        return redirect("/admin#deleted-projects")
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
                       messages: [AdminMessage], webApprovals: [WebScripts.Pending] = [],
                       disk: SystemAlerts.Disk? = nil, saveFailures: [SystemAlerts.SaveFailure] = [], deleted: [WorksheetStore.DeletedProject], user: User, csrf: String,
                       dataDirectoryPath: String, google: Bool, updates: PageUpdates.Subscription,
                       restoreFailure: (id: String, taken: Bool, name: String)? = nil,
                       raster: (status: RasterStatus, projects: [(name: String, title: String, allowed: Bool, web: WebPermission.Set?)])? = nil,
                       tokens: [String: [McpAccess.Token]] = [:], tokensRevoked: Int? = nil,
                       mcp: (enabled: Bool, changed: String?) = (false, nil), presence: AdminPresence = AdminPresence(),
                       photoChecked: [String: Date] = [:]) -> Response {
    let photoDates = DateFormatter()
    photoDates.locale = Locale(identifier: "hu_HU")
    photoDates.dateFormat = "yyyy. MM. dd. HH:mm"
    // AI-hozzáférés (MCP): a végpont kapcsolója (a tokeneket a felhasználók a Fiókom → AI-hozzáférés oldalon készítik).
    let mcpBlock = """
        <div class="access-block" id="mcp-endpoint">
          <h3>AI-hozzáférés (MCP)</h3>
          \(mcp.changed.map { "<p class=\"muted\" role=\"status\">Az MCP-végpont \($0 == "on" ? "bekapcsolva" : "kikapcsolva").</p>" } ?? "")
          <form method="post" action="/admin/mcp" class="stack">
            \(csrfInput(csrf))
            <label class="check"><input type="checkbox" name="enabled"\(mcp.enabled ? " checked" : "")>MCP-végpont bekapcsolva</label>
            <button class="button primary" type="submit">\(uiIcon("save"))Mentés</button>
          </form>
          <p class="muted">A végpont címe <code>/mcp</code>; alapból bekapcsolva. Kikapcsolva egyetlen token sem működik. Egy token a felhasználó összes projektjére szól (ahol a projekt beállításában az AI-hozzáférés nincs kikapcsolva). A tokenek a <a href="#users">Felhasználók</a> szekcióban látszanak és törölhetők; újat mindenki a <a href="/account/mcp">Fiókom → AI-hozzáférés</a> oldalon készít.</p>
        </div>
        """
    // Szekciójelvény: az a szekció kapja, amelyikben elintézendő tétel van (ezek adják össze a fejléc Admin gombjának
    // piros számát; AdminMessage).
    func sectionBadge(_ kinds: AdminMessage.Kind...) -> String {
        let count = messages.filter { kinds.contains($0.kind) }.reduce(0) { $0 + $1.count }
        return count == 0 ? "" : " <span class=\"section-badge\" title=\"\(count) elintézendő\">\(count > 99 ? "99+" : String(count))<span class=\"visually-hidden\"> elintézendő</span></span>"
    }
    let tokenCount = tokens.values.reduce(0) { $0 + $1.count }
    // Google-fiók mező: csak akkor látszik, ha a szerveren be van állítva a Google-bejelentkezés.
    func googleField(_ email: String?) -> String {
        !google ? "" : "<label>Google-fiók<input name=\"google\" type=\"email\" autocomplete=\"off\" maxlength=\"254\" value=\"\(escaped(email ?? ""))\" placeholder=\"nincs hozzárendelve\"></label>"
    }
    // A Felhasználók táblázatának mezői: a címke csak a felolvasónak (az oszlopfejléc mutatja), a mező súgója a neve.
    func userField(_ area: String, _ label: String, _ control: String) -> String {
        "<label class=\"user-field user-\(area)\" title=\"\(label)\"><span class=\"visually-hidden\">\(label)</span>\(control)</label>"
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
        // Az előző, sikertelen visszaállítás oka ennek a projektnek a sorában (a beírt név megmarad).
        let failure = restoreFailure?.id == project.id ? restoreFailure : nil
        let reason = failure.map { "<p class=\"error\" role=\"alert\">" + ($0.taken
            ? "Nem állítható vissza: ez a név foglalt vagy nem használható – adj meg másik nevet."
            : "Nem állítható vissza ezen a néven: érvénytelen név.") + "</p>" } ?? ""
        return """
        <form method="post" action="/admin/trash" class="rejected-request deleted-project">
          \(csrfInput(csrf))<input type="hidden" name="id" value="\(escaped(project.id))">
          <span><strong>\(escaped(project.name))</strong>\(project.date.map { " <small class=\"muted\">\(day.string(from: $0))</small>" } ?? "")</span>\(reason)
          <span class="deleted-actions">
            <input type="text" name="name" maxlength="180" class="deleted-rename" placeholder="Új név (nem kötelező)" aria-label="Visszaállítás új néven · \(escaped(project.name))"\(failure.map { " value=\"\(escaped($0.name))\" autofocus" } ?? "")>
            <button class="button" type="submit" name="action" value="restore">\(uiIcon("restore"))Visszaállítás</button>
            <label class="check"><input type="checkbox" name="confirm" data-enables="purge">Végleg</label>
            <button class="button danger" type="submit" name="action" value="purge" data-purge disabled>\(uiIcon("trash"))Törlés</button>
          </span>
        </form>
        """
    }.joined()
    let deletedPanel = deleted.isEmpty ? "" : """
        <section class="panel admin-panel admin-wide" id="deleted-projects">
          <h2>Törölt projektek <small class="muted">\(deleted.count)</small></h2>
          <p class="muted">A törölt projektek a projektmappa <code>.trash</code> mappájában vannak. A visszaállítás az eredeti néven történik, vagy – ha megadsz új nevet (pl. mert az eredeti közben foglalt lett) – azon; a végleges törlés nem vonható vissza.</p>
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
    // Adminisztrátori jelzések (AdminMessage): a fejléc jelvénye ide vezet.
    let messagePanel = messages.isEmpty ? "" : """
        <section class="panel admin-panel admin-messages admin-wide" id="admin-messages">
          <h2>Teendők</h2>
          <ul>\(messages.map { "<li data-kind=\"\($0.kind.rawValue)\"><a href=\"\(escaped($0.link))\">\(escaped($0.text))</a> <span class=\"section-badge\">\($0.count > 99 ? "99+" : String($0.count))</span></li>" }.joined())</ul>
        </section>
        """
    // Rendszer (SystemAlerts): kevés lemezterület (csak akkor látszik), sikertelen mentések listája nyugtázó gombbal.
    let lowDisk = disk.map(SystemAlerts.isLow) ?? false
    let failureRows = saveFailures.reversed().map { failure in
        "<li><code>\(escaped(failure.path))</code> <small class=\"muted\">\(day.string(from: failure.date))</small><br><small>\(escaped(failure.reason))</small></li>"
    }.joined()
    let systemPanel = !lowDisk && saveFailures.isEmpty ? "" : """
        <section class="panel admin-panel admin-wide" id="system">
          <h2>Rendszer\(sectionBadge(.lowDisk, .saveFailures))</h2>
          \(lowDisk ? "<p class=\"error\" role=\"alert\">Kevés a szabad hely az adatmappa lemezén: \(SystemAlerts.describe(disk!)). Ha elfogy, a mentések sikertelenek lesznek.</p>" : "")
          \(saveFailures.isEmpty ? "" : """
            <p>Sikertelen mentések és szinkronjelzések (a legutóbbiak; a szerver újraindításáig vagy nyugtázásig látszanak):</p>
            <ul class="admin-failures">\(failureRows)</ul>
            <form method="post" action="/admin/save-failures/clear">\(csrfInput(csrf))<button class="button" type="submit">Nyugtázás</button></form>
            """)
        </section>
        """
    // Weboldalak olyan projektben, amelynek az engedélyéről még nincs döntés (WebScripts): az oldal és a fájljai megnézhetők.
    func webPageURL(_ path: String) -> String {
        let parts = path.split(separator: "/").map(String.init)
        return "/" + (parts.dropLast().map(WorksheetPath.encodeSegment) + [encodeWebAsset(parts.last ?? "")]).joined(separator: "/") + "/"
    }
    func approvalItem(_ entry: WebScripts.Pending) -> String {
        let page = webPageURL(entry.path)
        let files = entry.scripts.map { file in
            "<a href=\"\(escaped(page + file.split(separator: "/").map { encodeWebAsset(String($0)) }.joined(separator: "/")))\" target=\"_blank\" rel=\"noopener\"><code>\(escaped(file))</code></a>"
        }.joined(separator: " ") + (entry.scriptCount > entry.scripts.count ? " … és még \(entry.scriptCount - entry.scripts.count)" : "")
        let inner = entry.path.split(separator: "/").dropFirst().joined(separator: "/")
        return """
        <li class="permission-web permission-web-page"><a href="\(escaped(page))" target="_blank" rel="noopener"><strong>\(escaped(inner.isEmpty ? entry.path : inner))</strong></a>
            <small class="muted">\(day.string(from: Date(timeIntervalSince1970: entry.date))) · használná: \(escaped((entry.missing ?? []).compactMap { WebPermission(rawValue: $0).flatMap { webPermissionLabels[$0] } }.joined(separator: ", ")))</small>
            <small class="permission-web-files">\(files)</small></li>
        """
    }
    let approvalsByProject = Dictionary(grouping: webApprovals) { String($0.path.split(separator: "/").first ?? "") }
    // Szerveres .web-raszterezés (ServerRaster.swift, docs/szerver-raszter-plan.md): kapcsoló, a renderelő állapota, a
    // projektenkénti engedély és az utolsó hibák – hogy látszódjon, miért nem a szerveren készül egy kép.
    // Projekt engedélyek: felül a raszterezés szerverszintű beállításai, alatta projektenként egy sor: mit tehetnek a projekt
    // weboldalai (gyorsgombok, lenyitva részletesen) és a raszterezés engedélye. Amelyik projektről még nincs döntés, pedig
    // volna mit engedélyezni, az elöl áll. A fejléc jelvénye a lap megnyitásakor olvasottá válik
    // (`WorksheetStore.markAdminSeen`).
    let permissionsPanel: String = {
        let projects = raster?.projects ?? []
        let known = Set(projects.map(\.name))
        let time = DateFormatter()
        time.dateFormat = "MM.dd. HH:mm:ss"
        func row(name: String, title: String, allowed: Bool?, web: WebPermission.Set? = nil) -> String {
            let pending = approvalsByProject[name] ?? []
            let rasterButton = allowed.map { allowed in """
                <form method="post" action="/admin/raster/project" class="permission-raster">
                  \(csrfInput(csrf))<input type="hidden" name="project" value="\(escaped(name))">
                  <button class="button small\(allowed ? " is-on" : "")" type="submit" aria-pressed="\(allowed)" \
                title="\(allowed ? "Szerveres raszterezés engedélyezve – kattintásra tiltás" : "Szerveres raszterezés nincs engedélyezve – kattintásra engedélyezés")">\
                \(uiIcon("camera"))Raszterezés: \(allowed ? "engedélyezve" : "tiltva")</button>
                </form>
                """ } ?? ""
            let fields = csrfInput(csrf) + "<input type=\"hidden\" name=\"project\" value=\"\(escaped(name))\">"
            let presets = allowed == nil ? "" : webPermissionPresets(web, action: "/admin/scripts/project", fields: fields, label: "Weboldalak · " + title)
            let options = allowed == nil ? "" : webPermissionDetails(web, action: "/admin/scripts/project", fields: fields)
            let pages = pending.isEmpty ? "" : "<p class=\"muted\">Weboldalak, amelyekhez engedély kellene:</p><ul class=\"permission-webs\">\(pending.map(approvalItem).joined())</ul>"
            let custom = web.map { !$0.isEmpty && $0 != WebPermission.own && $0 != WebPermission.all } ?? false
            return """
                <div class="permission-row\(pending.isEmpty ? "" : " is-waiting")" data-project="\(escaped(name))">
                  <div class="permission-head">
                    <span class="permission-name"><strong>\(escaped(title))</strong>\(title != name ? " <small class=\"muted\">\(escaped(name))</small>" : "")\
                \(pending.isEmpty ? "" : " <small class=\"permission-waiting\">nincs beállítva · \(pending.count) weboldal igényelné</small>")</span>
                    <div class="permission-buttons">\(presets)\(rasterButton)</div>
                  </div>
                  <details class="permission-details"><summary>Részletes beállítás\(custom ? " <small class=\"muted\">· egyedi</small>" : "")</summary>\(options)\(pages)</details>
                </div>
                """
        }
        // Az engedélyre váró projektek elöl (a lista egyszerre öt sort mutat, a többi görgethető: app.css).
        let ordered = projects.filter { approvalsByProject[$0.name] != nil } + projects.filter { approvalsByProject[$0.name] == nil }
        let rows = ordered.map { row(name: $0.name, title: $0.title, allowed: $0.allowed, web: $0.web) }.joined()
            + approvalsByProject.keys.filter { !known.contains($0) }.sorted().map { row(name: $0, title: $0, allowed: nil) }.joined()
        let settingsBlock: String = {
            guard let raster else { return "" }
            let on = settings.serverRaster == true, status = raster.status
            let binary = status.binary.map { "<code>\(escaped($0))</code>" + (status.version.map { " <small class=\"muted\">\(escaped($0))</small>" } ?? "") }
                ?? "<strong>nincs telepítve</strong> – a szerveren a <code>deploy/install.sh</code> telepíti (chromium-headless), vagy a <code>THINKNODES_CHROMIUM</code> változó adja meg"
            let processes = status.processes.isEmpty ? "nincs futó folyamat"
                : status.processes.map { "\(escaped($0.project)): " + ($0.busy ? "dolgozik" : "tétlen \($0.idleSeconds) mp") + ($0.queued > 0 ? ", \($0.queued) vár" : "") }.joined(separator: " · ")
            let problems = status.problems.isEmpty ? "" : "<details class=\"new-account\"><summary>Utolsó hibák (\(status.problems.count))</summary><ul>" +
                status.problems.map { "<li><small class=\"muted\">\(time.string(from: $0.at))</small> \(escaped($0.project)): \(escaped($0.reason))</li>" }.joined() + "</ul></details>"
            return """
                <details class="new-account permission-settings"\(on ? "" : " open")>
                  <summary class="button"><span>Szerveres raszterezés</span> <small class="muted">.web képek · \(on ? "bekapcsolva" : "kikapcsolva")</small></summary>
                  <p class="muted">Bekapcsolva a .web dobozok képét (pillanatkép, passzív kép, bélyegkép) a szerveren futó fej nélküli Chrome készíti a böngészőbeli képkészítés helyett – csak a lent engedélyezett projektekben. Ilyenkor a .web oldal JavaScriptje a szerveren is fut (a képet kérő szerkesztő jogával, csak a saját szerver felé). Ha a szerver éppen nem tudja elkészíteni a képet, a szerkesztő a böngészős módszerre vált, és kiírja az okot.</p>
                  <form method="post" action="/admin/raster" class="stack">
                    \(csrfInput(csrf))
                    <label class="check"><input type="checkbox" name="enabled"\(on ? " checked" : "")>Szerveres raszterezés bekapcsolva</label>
                    <label>Összesen: egyszerre legfeljebb ennyi Chrome-folyamat fut (1–\(ServerRaster.processCeiling))
                      <input type="number" name="processes" min="1" max="\(ServerRaster.processCeiling)" step="1" value="\(ServerRaster.shared.limits.processes)" required></label>
                    <label>Projektenként: legfeljebb ennyi kép várhat a sorban (1–\(ServerRaster.queueCeiling)); projektenként egy folyamat, egyszerre egy kép készül
                      <input type="number" name="queue" min="1" max="\(ServerRaster.queueCeiling)" step="1" value="\(ServerRaster.shared.limits.queue)" required></label>
                    <p class="muted">Ha a korlát betelt, a szerkesztő kiírja az okot, és a képet a böngésző készíti el.</p>
                    <button class="button primary" type="submit">\(uiIcon("save"))Mentés</button>
                  </form>
                  <p>Renderelő: \(binary)<br>Folyamatok (legfeljebb \(ServerRaster.shared.limits.processes), projektenként egy; soronként legfeljebb \(ServerRaster.shared.limits.queue) várakozó kép): \(processes)<br>Elkészült képek: \(status.made)\(status.made > 0 ? ", átlagosan \(status.averageMs) ms" : "")</p>
                  \(problems)
                </details>
                """
        }()
        guard raster != nil || !webApprovals.isEmpty else { return "" }
        return """
            <section class="panel admin-panel admin-wide" id="project-permissions">
              <h2>Projekt engedélyek\(webApprovals.isEmpty ? "" : " <small class=\"muted\">· \(approvalsByProject.count) projekt nincs beállítva</small>")</h2>
              <p class="muted">Projektenként egy sor. <strong>Raszterezés</strong>: a projekt .web képeit a szerver készítheti (ha a szerveres raszterezés be van kapcsolva). <strong>Weboldalak</strong>: mit tehetnek a projekt weboldalai (.web) – egy beállítás a projekt minden mostani és későbbi oldalára, az AI által készítettekre is. <strong>Letiltva</strong>: JavaScript és külső elérés nélkül. <strong>Belső</strong>: JavaScript, űrlap és párbeszédablak, külső forrás nélkül. <strong>Minden</strong>: külső címek is (CDN, Tailwind, webbetű, kép, API), új lap, letöltés, teljes képernyő. A részletes beállításban egyenként választhatók. JavaScriptet és külső elérést csak olyan projektnek adj, amelynek a szerkesztőiben megbízol (SECURITY.md).</p>
              \(settingsBlock)
              <div class="permission-list" role="region" aria-label="Projektek engedélyei" tabindex="0">\(rows.isEmpty ? "<p class=\"muted\">Nincs projekt.</p>" : rows)</div>
            </section>
            """
    }()
    let requestPanel = requests.pending.isEmpty && requests.rejected.isEmpty && !(google && access.requests) ? "" : """
        <section class="panel admin-panel admin-wide" id="access-requests">
          <h2>Hozzáférési kérelmek\(sectionBadge(.accessRequests))</h2>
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
    // A felhasználó AI-tokenjei (MCP) a sora alatt: jelölőnégyzet tokenenként, a törlés a szekció alján egy közös gomb
    // (az űrlap a `form` attribútummal kötött, így a kijelölés felhasználókon átível).
    let stamp = DateFormatter()
    stamp.dateFormat = "yyyy-MM-dd HH:mm"
    func tokenRows(_ name: String) -> String {
        guard let list = tokens[name], !list.isEmpty else { return "" }
        let rows = list.map { token in
            """
            <li><label class="check"><input type="checkbox" name="tokens[]" value="\(escaped(token.id))" form="mcp-token-delete" aria-label="AI-token kijelölése törlésre · \(escaped(name)) · \(escaped(token.label))">
              <span class="token-label">\(escaped(token.label))</span></label>
              <span class="muted">létrehozva \(day.string(from: token.created))</span>
              <span class="muted">\(token.used.map { "utoljára használva " + stamp.string(from: $0) } ?? "még nem használt")</span></li>
            """
        }.joined()
        return "<div class=\"user-tokens\"><span class=\"user-tokens-title\">AI-tokenek <small class=\"muted\">\(list.count)</small></span><ul>\(rows)</ul></div>"
    }
    let tokenPanel = tokenCount == 0 && tokensRevoked == nil ? "" : """
        <form method="post" action="/admin/mcp-tokens" id="mcp-token-delete" class="token-delete">
          \(csrfInput(csrf))
          \(tokensRevoked.map { "<p class=\"muted\" role=\"status\">\($0 == 0 ? "Nem volt kijelölt token." : "\($0) AI-token törölve.")</p>" } ?? "")
          \(tokenCount == 0 ? "" : """
            <label class="check"><input type="checkbox" data-check-all="tokens[]">Mind kijelölése</label>
            <button class="button danger" type="submit">\(uiIcon("trash"))Kijelölt AI-tokenek törlése</button>
            <small class="muted">A törölt tokennel az AI azonnal elveszti a hozzáférést; a művelet nem vonható vissza.</small>
            """)
        </form>
        """
    let accountRows = users.map { account in
        let currentAvatar = settings.preferences?[account.name]?.avatar ?? 1
        let explicitColor = settings.preferences?[account.name]?.color
        let currentColor = settings.color(for: account.name)
        let photo = settings.photoAddress(of: account.name)
        // A Google-fotó keret nélkül, az ikonokkal azonos méretben (2026-12-14).
        let avatarIcon = avatarMarkup(currentAvatar, color: currentColor, photo: photo, framed: false)
        // A Google-profilkép állapota a párbeszédablakban: mikor ellenőrizte a szerver utoljára (belépéskor frissül).
        let photoNote = photo == nil ? "" : "<p class=\"muted account-hint\">Avatarja a Google-profilképe"
            + (photoChecked[account.name].map { "; utoljára ellenőrizve: " + photoDates.string(from: $0) } ?? "") + ". Ikon választásával a kép törlődik.</p>"
        let dialogID = "avatar-" + escaped(account.name)
        // A Törlés helye minden sorban megvan (a saját fióknál letiltott gomb), így a sorok egy rácsba esnek. Ikongomb: a sor
        // végén, a Mentéstől elkülönítve; a felirata a súgóban és a felolvasónak.
        let delete = user.name == account.name
            ? "<div class=\"account-delete\"><button class=\"button small danger icon-button\" type=\"button\" disabled title=\"A saját fiókodat nem törölheted\" aria-label=\"Törlés (a saját fiókodat nem törölheted)\">\(uiIcon("trash"))</button></div>"
            : """
            <form method="post" action="/admin/users/delete" class="account-delete">
              \(csrfInput(csrf))<input type="hidden" name="name" value="\(escaped(account.name))">
              <button class="button small danger icon-button" type="submit" title="Törlés" aria-label="Törlés · \(escaped(account.name))">\(uiIcon("trash"))</button>
            </form>
            """
        return """
            <div class="account-row user-row">
              <button type="button" class="button current-avatar" data-avatar-dialog="\(dialogID)" aria-haspopup="dialog" aria-label="Avatar kiválasztása · \(escaped(account.name))">\(avatarIcon)</button>
              <dialog id="\(dialogID)" class="panel avatar-dialog" aria-labelledby="\(dialogID)-title">
                <form method="dialog" class="panel-head"><button class="panel-close" aria-label="Bezárás" title="Bezárás (Esc)">\(uiIcon("close"))</button>\
                <h3 id="\(dialogID)-title">Avatar és szín · \(escaped(account.name))</h3></form>
                \(photoNote)
                \(appearanceForms(name: account.name, avatar: photo == nil ? currentAvatar : 0, color: currentColor, explicitColor: explicitColor, csrf: csrf, base: "/admin"))
              </dialog>
              <form method="post" action="/admin/users" class="\(fieldsClass) user-fields">
                \(csrfInput(csrf))<input type="hidden" name="name" value="\(escaped(account.name))">
                <strong class="user-name">\(escaped(account.name))\(user.name == account.name ? " <small class=\"muted\">(te)</small>" : "")</strong>
                \(userField("role", "Szerepkör", roles(account.role)))
                \(userField("pass", "Új jelszó", "<input name=\"password\" type=\"password\" autocomplete=\"new-password\" minlength=\"10\" placeholder=\"Új jelszó\">"))
                \(google ? userField("google", "Google-fiók", "<input name=\"google\" type=\"email\" autocomplete=\"off\" maxlength=\"254\" value=\"\(escaped(account.google ?? ""))\" placeholder=\"Google-fiók\">") : "")
                <button class="button small user-save" type="submit">\(uiIcon("save"))Mentés</button>
              </form>
              \(delete)
              \(presence.cells[account.name] ?? "")
            </div>\(tokenRows(account.name))
            """
    }.joined()
    // Fülek (2026-12-14): a szakaszok fülenként (admin-tabs.js); a régi horgonyok (`#users`, `#project-permissions`, …) a
    // tartalmazó fület nyitják. Szkript nélkül minden fül látszik egymás alatt, a fülsor ugrólinkként működik.
    let overviewTab = messagePanel + systemPanel
    func tabLink(_ id: String, _ label: String, _ extra: String = "") -> String {
        "<a class=\"admin-tab-link\" id=\"tab-\(id)-link\" href=\"#tab-\(id)\">\(label)\(extra)</a>"
    }
    let overviewCount = messages.reduce(0) { $0 + $1.count }
    let tabBar = "<nav class=\"admin-tabs\" aria-label=\"Beállítások szakaszai\">"
        + (overviewTab.isEmpty ? "" : tabLink("teendok", "Teendők", overviewCount == 0 ? "" : " <span class=\"section-badge\">\(overviewCount > 99 ? "99+" : String(overviewCount))</span>"))
        + tabLink("felhasznalok", "Felhasználók", " <small>\(users.count)</small>")
        + tabLink("hozzaferesek", "Hozzáférések", sectionBadge(.accessRequests))
        + tabLink("engedelyek", "Projekt engedélyek", webApprovals.isEmpty ? "" : " <small class=\"admin-tab-waiting\">\(approvalsByProject.count)</small>")
        + (deletedPanel.isEmpty ? "" : tabLink("torolt", "Törölt projektek", " <small>\(deleted.count)</small>"))
        + "</nav>"
    return htmlPage(title: "Beállítások", body: """
        \(siteHeader(user: user, csrf: csrf, showAdminLogout: true))
        <script type="module" src="/admin-avatars.js?v=4"></script>
        <script type="module" src="/admin-presence.js?v=3"></script>
        <script type="module" src="/inplace-forms.js?v=2"></script>
        <script type="module" src="/admin-tabs.js?v=1"></script>
        <main class="shell admin-shell" data-inplace=".admin-shell, .site-header .header-actions">
          <h1>Beállítások</h1>
          \(tabBar)
          <div class="admin-columns">
          \(overviewTab.isEmpty ? "" : "<div class=\"admin-tab\" id=\"tab-teendok\" aria-labelledby=\"tab-teendok-link\">" + overviewTab + "</div>")
          <div class="admin-tab" id="tab-felhasznalok" aria-labelledby="tab-felhasznalok-link">
          <section class="panel admin-panel admin-users admin-wide" id="users" \(presence.feed)>
            <h2>Felhasználók <small class="muted">\(users.count)</small> \(presence.countLabel)</h2>
            <div class="user-table\(google ? " with-google" : "")">
              <div class="user-head" aria-hidden="true"><span class="user-name">Felhasználó</span><span class="user-role">Szerepkör</span><span class="user-pass">Új jelszó</span>\(google ? "<span class=\"user-google\">Google-fiók</span>" : "")</div>
              \(accountRows)
            </div>
            \(presence.guests)
            \(tokenPanel)
            <details class="new-account">
              <summary class="button">\(uiIcon("plus"))Új felhasználó</summary>
              <form method="post" action="/admin/users" class="\(fieldsClass) user-fields new-user-fields">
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
          <div class="admin-tab" id="tab-hozzaferesek" aria-labelledby="tab-hozzaferesek-link">
          <section class="panel admin-panel admin-wide" id="access">
            <h2>Hozzáférések</h2>
            <div class="access-grid">
              <div class="access-block">
                <h3>Megtekintés és belépés</h3>
                <form method="post" action="/admin/settings" class="stack">
                  \(csrfInput(csrf))
                  <label class="check"><input type="checkbox" name="requireLogin"\(settings.requireLogin ? " checked" : "")>Megtekintéshez is szükséges bejelentkezni</label>
                  \(accessFields)
                  <button class="button primary" type="submit">\(uiIcon("save"))Mentés</button>
                </form>
              </div>
              \(mcpBlock)
            </div>
          </section>
          \(requestPanel)
          </div>
          <div class="admin-tab" id="tab-engedelyek" aria-labelledby="tab-engedelyek-link">
          \(permissionsPanel)
          </div>
          \(deletedPanel.isEmpty ? "" : "<div class=\"admin-tab\" id=\"tab-torolt\" aria-labelledby=\"tab-torolt-link\">" + deletedPanel + "</div>")
          </div>
          <p class="admin-data-path muted">Projektmappa (az aktív projektadatok teljes elérési útja): <code class="admin-path">\(escaped(dataDirectoryPath))</code></p>
        </main>
        """, updates: updates)
}

/// Az admin Felhasználók szakaszának jelenléte (2026-12-14; korábban külön „Jelenlévők” szakasz, docs/google-avatar-plan.md
/// 10. pont): felhasználónként egy sor – jelen van-e, és ha igen, melyik projektben és ott hol (oldaltérkép, Chat, lap –
/// szerkeszti vagy nézi); ha bejelentkezett, de egyik projektben sincs, a legutóbbi kérése ideje; különben mikor volt
/// utoljára (LoginLog). A szakasz alján a vendégek projektenként. Élő frissítés: a `presence` csatorna (PageUpdates)
/// változásakor az admin-presence.js lekéri a darabot (`GET /admin/presence`, `fragment`), és soronként cseréli a cellákat.
struct AdminPresence {
    /// Felhasználó → a jelenléti sor (`.user-presence[data-presence-user]`).
    var cells: [String: String] = [:]
    /// A jelenlévők száma (a szakasz címében) és a vendégek sora (üresen is megvan: a helye cserélhető).
    var count = 0
    var guests = "<p class=\"muted presence-guests\" data-presence-guests hidden></p>"
    /// A változás csatornája: `data-refresh`, `data-feed`, `data-version` (a Felhasználók szakaszán).
    var feed = ""
    var countLabel: String { "<small class=\"muted\" data-presence-count>\(count == 0 ? "" : "· \(count) jelen")</small>" }
    /// A `GET /admin/presence` válasza: minden cella, a számláló és a vendégek egy csatornát hordozó tárolóban.
    var fragment: String {
        "<div id=\"presence\" \(feed)>" + countLabel + cells.keys.sorted().compactMap { cells[$0] }.joined() + guests + "</div>"
    }
}

func adminPresence(live: Collaboration, store: WorksheetStore, now: Date = Date()) -> AdminPresence {
    let accounts = ((try? store.allUsers()) ?? []).map(\.name)
    // A változás csatornája (`PageUpdates.Scope.presence`): a feliratkozás az összesítés előtt, így a közben történt
    // változás sem vész el (a kliens hosszú lekérdezése rögtön visszatér, és újra lekéri a darabot).
    let feed = live.pages.subscribe(.presence)
    let (people, guests) = live.serverPeople()
    let recent = live.recentActivity(now: now)
    let projectName = { (key: String) in key.removingPercentEncoding ?? key }
    let encode = { (path: String) in path.split(separator: "/").map { WorksheetPath.encodeSegment(String($0)) }.joined(separator: "/") }
    func placeLink(_ key: String, _ place: ProjectPlace) -> String {
        // A lap a szerkesztő címén (`/projekt/mappa/?page=lap`), a mappa az oldaltérképén, a Chat a projekt Chat oldalán.
        let href: String
        if let sheet = place.sheet {
            href = (try? store.sheetPath(url: sheet.isEmpty ? key : key + "/" + encode(sheet)))?.address ?? "/" + key + "/"
        } else if place.chat { href = "/" + key + "/?chat" }
        else { href = "/" + key + "/" + (place.folder.map { $0.isEmpty ? "" : encode($0) + "/" } ?? "") + "?map" }
        return "<a href=\"\(escaped(href))\"\(place.away ? " class=\"muted\"" : "")>\(escaped(place.label))</a>"
    }
    let iso = ISO8601DateFormatter()
    let dates = DateFormatter()
    dates.locale = Locale(identifier: "hu_HU")
    dates.dateFormat = "yyyy. MM. dd. HH:mm"
    func ago(_ date: Date) -> String {
        let minutes = Int(now.timeIntervalSince(date) / 60)
        return minutes < 1 ? "most" : "\(minutes) perce"
    }
    // Az utolsó belépés és a bejelentkezett idő (LoginLog): a belépéstől a kilépésig, illetve az utolsó kérésig.
    func loginText(_ name: String, active: Bool) -> String {
        guard let entry = live.logins.entry(name) else { return "Még nem lépett be (a napló 2026-12-13 óta)" }
        let now = active && entry.out != true
        guard let login = entry.login else { return "Utoljára aktív: " + dates.string(from: Date(timeIntervalSince1970: entry.seen)) }
        return "Utolsó belépés: " + dates.string(from: Date(timeIntervalSince1970: login))
            + (entry.duration.map { " · " + (now ? "eddig " : "") + loginDuration($0) } ?? "")
    }
    let present = Dictionary(people.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
    var result = AdminPresence()
    for name in accounts {
        let state: String, attributes: String
        if let person = present[name] {
            var byProject: [(String, [ProjectPlace])] = []
            for (key, place) in person.places {
                if let index = byProject.firstIndex(where: { $0.0 == key }) { byProject[index].1.append(place) } else { byProject.append((key, [place])) }
            }
            let places = byProject.map { key, list in
                "<span class=\"presence-project\"><a href=\"/\(escaped(key))/\"><strong>\(escaped(projectName(key)))</strong></a>: "
                    + list.map { placeLink(key, $0) }.joined(separator: ", ") + "</span>"
            }.joined()
            state = "<span class=\"presence-state\">Jelen van</span><span class=\"presence-places\">\(places)</span>"
            attributes = " data-online" + (person.away ? " data-away" : "")
            result.count += 1
        } else if let seen = recent[name] {
            state = "<span class=\"presence-state\">Bejelentkezve</span><span class=\"presence-places muted\">Projekten kívül · <time data-ago datetime=\"\(iso.string(from: seen))\">\(ago(seen))</time></span>"
            attributes = " data-online data-away"
            result.count += 1
        } else {
            state = "<span class=\"presence-state\">Nincs jelen</span>"
            attributes = ""
        }
        let active = present[name] != nil || recent[name] != nil
        result.cells[name] = "<div class=\"user-presence\" data-presence-user=\"\(escaped(name))\"\(attributes)>\(state)"
            + "<small class=\"presence-login muted\">\(escaped(loginText(name, active: active)))</small></div>"
    }
    if !guests.isEmpty {
        result.guests = "<p class=\"muted presence-guests\" data-presence-guests>Vendégek: "
            + guests.sorted { $0.key < $1.key }.map { "\(escaped(projectName($0.key))) \($0.value)" }.joined(separator: ", ") + "</p>"
    }
    result.feed = "data-refresh=\"/admin/presence\" data-feed=\"\(feed.id.uuidString)\" data-version=\"\(feed.version.uuidString)\""
    return result
}

/// A jelenlét frissítő darabja (`GET /admin/presence`; a tesztek is ezt nézik).
func adminPresenceSection(live: Collaboration, store: WorksheetStore, now: Date = Date()) -> String {
    adminPresence(live: live, store: store, now: now).fragment
}

/// Bejelentkezett idő olvashatóan: „1 percnél rövidebb”, „25 perc”, „2 óra 5 perc”, „3 nap 4 óra”.
func loginDuration(_ seconds: Double) -> String {
    let minutes = Int(seconds / 60)
    if minutes < 1 { return "1 percnél rövidebb" }
    if minutes < 60 { return "\(minutes) perc" }
    let hours = minutes / 60
    if hours < 24 { return "\(hours) óra" + (minutes % 60 == 0 ? "" : " \(minutes % 60) perc") }
    return "\(hours / 24) nap" + (hours % 24 == 0 ? "" : " \(hours % 24) óra")
}

/// Avatar- és színválasztó űrlapok (az admin felhasználólistájának párbeszédablaka és a Fiókom oldal közös része).
/// `base`: `/admin` (a `name` mezővel jelölt felhasználónak) vagy `/account` (a bejelentkezett felhasználónak, név nélkül).
/// `photo` (csak `/account`): a Google-profilkép gombja – nil: nincs Google-fiók összekötve (a gomb nem látszik).
private func appearanceForms(name: String, avatar: Int, color: String, explicitColor: String?, csrf: String, base: String,
                             photo: (active: Bool, known: Bool)? = nil) -> String {
    let target = base == "/admin" ? "<input type=\"hidden\" name=\"name\" value=\"\(escaped(name))\">" : ""
    let photoForm = photo.map { photo in
        photo.known
            ? "<form class=\"photo-choice\" method=\"post\" action=\"/account/photo\">\(csrfInput(csrf))<button class=\"button\" type=\"submit\" aria-pressed=\"\(photo.active)\">\(uiIcon("camera"))Google-profilkép</button>"
                + "<span class=\"muted account-hint\">\(photo.active ? "Most ez az avatarod; ikon választásával törlődik." : "A Google-fiókod képe legyen az avatarod.")</span></form>"
            : "<p class=\"muted account-hint\">A Google-profilképed avatarnak: lépj be egyszer a Google-fiókoddal.</p>"
    } ?? ""
    let avatars = (1...avatarCount).map { number in
        "<button name='avatar' value='\(number)' aria-label='Avatar \(number)' aria-pressed='\(avatar == number)'>\(avatarSymbol(number, color: color))</button>"
    }.joined()
    let swatches = userPalette.map { swatch in
        "<button name='color' value='\(swatch)' aria-label='Szín \(swatch)' aria-pressed='\(explicitColor == swatch)'><svg viewBox='0 0 1 1' aria-hidden='true'><rect width='1' height='1' rx='.2' fill='\(swatch)'/></svg></button>"
    }.joined()
    return """
        \(photoForm)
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

/// Fiókom (`/account`): a bejelentkezett felhasználó maga állítja az avatarját, a színét, a megjeleníthető nevét és a
/// jelszavát, és maga köti össze / választja le a Google-fiókját. A szerepkört és a felhasználónevet az admin kezeli.
/// Szkript nélkül is működik (sima űrlapok, átirányítás).
/// A Fiókom oldal projektjei: amelyekben a kérő létrehozó vagy szerkesztő. Projektenként a főlap (kártyához), az olvasatlan
/// Log-bejegyzések (a neki szólók elöl) és a csevegések olvasatlan említései.
private struct AccountInbox: Sendable {
    struct Project: Sendable {
        let key: String
        let title: String
        let main: WorksheetPath
        let revision: Int
        /// A projekt saját képének ideje; nil: a főlap bélyegképe.
        let picture: Date?
        /// A főlap bélyegképének változata (WorksheetStore.thumbnailStamp).
        let thumbnail: Int
        let owner: Bool
        let tickets: [TicketSummary]
        let more: Int
        let context: TrackRowContext
        let mentions: [ChatMessage]
    }
    var projects: [Project] = []
    var unseen = 0
    var direct = 0
    var mentions = 0
}

/// A bejegyzés neked szól: címzett, említett vagy felelős vagy (vagy egy csoportod).
private func addressed(_ ticket: TicketSummary, to me: String, groups: Set<String>) -> Bool {
    let names = Set(ticket.recipients + ticket.mentions + [ticket.assignee].compactMap { $0 })
    return names.contains(me) || !names.isDisjoint(with: groups)
}

/// A Fiókom számlálóinak gombjai (2026-12-14): az olvasatlanok egy csoportja olvasott lesz a tag projektjeiben (ugyanazokban,
/// amelyeket a Fiókom összesít). `log`: minden olvasatlan Log-bejegyzés; `direct`: csak a neked szólók; `mentions`: a
/// csevegések említései. A fejléc jelvényei a szokásos élő úton frissülnek (Track `onChange`, említés-figyelő).
private func markAccountRead(_ what: String, store: WorksheetStore, track: TrackStore, user: User, unlocks: Set<String>) throws {
    let now = Date()
    for item in (try? store.list(user: user, rootsOnly: true, unlocks: unlocks)) ?? [] {
        let name = item.path.parts[0]
        guard let access = try? store.access(item.path, sheet: item.worksheet, user: user, unlocks: unlocks),
              access.projectRule.owner == user.name || access.editorNames.contains(user.name) || user.role == .admin else { continue }
        if what == "mentions" {
            if !store.unreadMentions(project: name, user: user, unlocks: unlocks).isEmpty {
                try store.markChatRead(project: name, time: now, user: user, unlocks: unlocks)
            }
            continue
        }
        guard let trackAccess = try? store.trackAccess(name, user: user, unlocks: unlocks),
              let snapshot = try? track.snapshot(trackAccess.project, rights: trackAccess.rights), let me = snapshot.me,
              !snapshot.unseen.isEmpty else { continue }
        func perform(_ request: TrackRequest) throws {
            _ = try track.perform(trackAccess.project, request, rights: trackAccess.rights, members: trackAccess.members)
        }
        if what == "log" { try perform(TrackRequest(action: "readAll")); continue }
        let unseen = Set(snapshot.unseen), mine = Set(snapshot.groups.filter { $0.members.contains(me) }.map(\.name))
        for ticket in snapshot.tickets where ticket.trashed == nil && unseen.contains(ticket.id) && addressed(ticket, to: me, groups: mine) {
            try perform(TrackRequest(action: "seen", id: ticket.id))
        }
    }
}

private func accountInbox(store: WorksheetStore, track: TrackStore, user: User, unlocks: Set<String>) -> AccountInbox {
    var result = AccountInbox()
    let settings = try? store.settings()
    let mains = ((try? store.list(user: user, rootsOnly: true, unlocks: unlocks)) ?? [])
        .sorted { $0.path.parts[0].localizedStandardCompare($1.path.parts[0]) == .orderedAscending }
    for item in mains {
        let name = item.path.parts[0]
        guard let access = try? store.access(item.path, sheet: item.worksheet, user: user, unlocks: unlocks) else { continue }
        let owner = access.projectRule.owner == user.name
        // A tag (létrehozó, szerkesztő) projektjei; az admin minden projektet lát (tagság nélkül is kezeli őket).
        guard owner || access.editorNames.contains(user.name) || user.role == .admin else { continue }
        var tickets: [TicketSummary] = [], listedCount = 0
        var context = TrackRowContext(unseen: [], people: [:], groups: [], me: user.name)
        if let trackAccess = try? store.trackAccess(name, user: user, unlocks: unlocks),
           let snapshot = try? track.snapshot(trackAccess.project, rights: trackAccess.rights), let me = snapshot.me {
            let unseen = Set(snapshot.unseen)
            let mine = Set(snapshot.groups.filter { $0.members.contains(me) }.map(\.name))
            func direct(_ ticket: TicketSummary) -> Bool { addressed(ticket, to: me, groups: mine) }
            let listed = snapshot.tickets.filter { $0.trashed == nil && unseen.contains($0.id) }
                .sorted { a, b in direct(a) != direct(b) ? direct(a) : a.updated > b.updated }
            result.unseen += listed.count
            result.direct += listed.filter(direct).count
            listedCount = listed.count
            tickets = Array(listed.prefix(3))
            var people: [String: TrackRowContext.Person] = [:]
            for person in Set(tickets.flatMap { [$0.author] + [$0.assignee].compactMap { $0 } }) {
                people[person] = .init(person, settings: settings, photos: true)
            }
            // A csoportok tagsága csak annak megy ki, aki írhat; a saját csoportjai a „neked szól” jelhez kellenek.
            let writer = trackAccess.rights.write
            let groups = snapshot.groups.map { writer || $0.members.contains(me) ? $0 : TrackGroup(name: $0.name, members: []) }
            context = TrackRowContext(unseen: unseen, people: people, groups: groups, me: me,
                                      linkBase: "/" + WorksheetPath.encodeSegment(name) + "/?log&from=" + encodeQuery("/account"))
        }
        let mentions = store.unreadMentions(project: name, user: user, unlocks: unlocks)
        result.mentions += mentions.count
        result.projects.append(.init(key: name, title: store.folderTitles([name]).first ?? name, main: item.path, revision: item.worksheet.revision,
                                     picture: store.projectPictureDate(name), thumbnail: store.thumbnailStamp(item.path), owner: owner, tickets: tickets, more: listedCount - tickets.count, context: context, mentions: mentions))
    }
    return result
}

private func configureAccount(_ app: any RoutesBuilder, store: WorksheetStore, live: Collaboration, track: TrackStore, passwordAttempts: PasswordAttempts,
                              google: Bool = false, googleSignIn: GoogleSignIn? = nil) {
    /// A bejelentkezett, tárolt fiókkal rendelkező felhasználó (a tesztmód névtelen „Tester” látogatójának nincs fiókja).
    @Sendable func member(_ req: Request) throws -> (SessionInfo, User, String) {
        let identity = try session(req, store: store)
        guard let user = identity.user, let csrf = identity.csrf else { throw Abort(.unauthorized) }
        return (identity, user, csrf)
    }

    app.get("account") { req async throws -> Response in
        let identity = try session(req, store: store)
        guard let user = identity.user, let csrf = identity.csrf else { return redirect("/login?next=/account") }
        let (stored, inbox) = try await req.application.threadPool.runIfActive {
            (try store.user(named: user.name) != nil, accountInbox(store: store, track: track, user: user, unlocks: identity.unlocks))
        }
        let settings = try store.settings()
        let errors = ["google-taken": "Ez a Google-fiók már egy másik felhasználóhoz tartozik.",
                      "photo": "A Google-profilkép nem tölthető le. Lépj be egyszer a Google-fiókoddal, és próbáld újra."]
        return accountPage(user: user, stored: stored, settings: settings, csrf: csrf, notice: req.query[String.self, at: "ok"],
                           problem: req.query[String.self, at: "err"].flatMap { errors[$0] },
                           panel: req.query[String.self, at: "tab"].flatMap { ["pro": "profile", "ava": "profile", "pw": "password", "nev": "profile", "google": "profile"][$0] },
                           google: google, inbox: inbox)
    }

    // A számlálók gombjai: olvasottá tétel, majd vissza a Fiókomra.
    app.post("account", "read") { req async throws -> Response in
        struct Form: Content { var what: String; var csrf: String }
        let (identity, user, _) = try member(req)
        let form = try req.content.decode(Form.self)
        try verify(req, token: form.csrf)
        guard ["log", "direct", "mentions"].contains(form.what) else { throw Abort(.badRequest) }
        try await req.application.threadPool.runIfActive {
            try markAccountRead(form.what, store: store, track: track, user: user, unlocks: identity.unlocks)
        }
        return redirect("/account")
    }

    app.post("account", "name") { req async throws -> Response in
        struct Form: Content { var displayName: String; var csrf: String }
        let (_, user, csrf) = try member(req)
        let form = try req.content.decode(Form.self)
        try verify(req, token: form.csrf)
        do {
            try store.assignDisplayName(form.displayName, to: user.name)
        } catch let error as any AbortError where error.status == .unprocessableEntity {
            let page = accountPage(user: user, stored: true, settings: try store.settings(), csrf: csrf, problem: error.reason, panel: "name",
                                   google: google, inbox: try await req.application.threadPool.runIfActive { accountInbox(store: store, track: track, user: user, unlocks: []) })
            page.status = .unprocessableEntity
            return page
        }
        live.accountChanged()
        return redirect("/account?ok=name")
    }

    // Saját Google-fiók leválasztása: a jelenlegi jelszóval (a fiók utána jelszóval lép be).
    app.post("account", "google-unlink") { req async throws -> Response in
        struct Form: Content { var current: String; var csrf: String }
        let (_, user, csrf) = try member(req)
        let form = try req.content.decode(Form.self)
        try verify(req, token: form.csrf)
        let attemptKey = "account:" + user.name.lowercased()
        func failure(_ status: HTTPResponseStatus, _ message: String) async throws -> Response {
            let inbox = try await req.application.threadPool.runIfActive { accountInbox(store: store, track: track, user: user, unlocks: []) }
            let page = accountPage(user: user, stored: true, settings: try store.settings(), csrf: csrf, problem: message, panel: "google",
                                   google: google, inbox: inbox)
            page.status = status
            return page
        }
        guard passwordAttempts.allowed(req, target: attemptKey) else { return try await failure(.tooManyRequests, PasswordAttempts.message) }
        do {
            let updated = try await req.application.threadPool.runIfActive { try store.unlinkOwnGoogle(name: user.name, current: form.current) }
            // A Google-lal indult munkamenet a leválasztással megszűnne: a saját munkamenet jelszavasként él tovább.
            try await signIn(req, user: updated)
            live.accountChanged()
            return redirect("/account?ok=google-off")
        } catch let error as any AbortError where error.status == .forbidden {
            passwordAttempts.failed(req, target: attemptKey)
            return try await failure(.forbidden, error.reason)
        }
    }

    app.post("account", "avatar") { req -> Response in
        struct Form: Content { var avatar: Int; var csrf: String }
        let (_, user, _) = try member(req)
        let form = try req.content.decode(Form.self)
        try verify(req, token: form.csrf)
        try store.assignAvatar(form.avatar, to: user.name)
        live.accountChanged()
        return redirect("/account?ok=avatar")
    }

    // A Google-profilkép legyen az avatar (Fiókom, „Avatar és szín”): a kép most töltődik le (UserPhotos.swift).
    app.post("account", "photo") { req async throws -> Response in
        struct Form: Content { var csrf: String }
        let (_, user, _) = try member(req)
        let form = try req.content.decode(Form.self)
        try verify(req, token: form.csrf)
        guard let googleSignIn, let download = try store.requestGooglePhoto(name: user.name) else { return redirect("/account?tab=ava&err=photo") }
        let stored = await downloadGooglePhoto(download, google: googleSignIn, client: req.application.client, store: store, live: live, logger: req.logger)
        return redirect(stored ? "/account?ok=photo" : "/account?tab=ava&err=photo")
    }

    app.post("account", "color") { req -> Response in
        struct Form: Content { var color: String; var csrf: String }
        let (_, user, _) = try member(req)
        let form = try req.content.decode(Form.self)
        try verify(req, token: form.csrf)
        try store.assignColor(form.color.isEmpty ? nil : form.color, to: user.name)
        live.accountChanged()
        return redirect("/account?ok=color")
    }

    app.post("account", "password") { req async throws -> Response in
        struct Form: Content { var current: String?; var password: String; var confirm: String; var csrf: String }
        let (_, user, csrf) = try member(req)
        let form = try req.content.decode(Form.self)
        try verify(req, token: form.csrf)
        func failure(_ status: HTTPResponseStatus, _ message: String) throws -> Response {
            let page = accountPage(user: user, stored: true, settings: try store.settings(), csrf: csrf, problem: message, panel: "password",
                                   google: google, inbox: accountInbox(store: store, track: track, user: user, unlocks: []))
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
            return redirect("/account?ok=password")
        } catch let error as any AbortError where error.status == .forbidden {
            passwordAttempts.failed(req, target: attemptKey)
            return try failure(.forbidden, error.reason)
        } catch let error as any AbortError where error.status != .internalServerError {
            return try failure(error.status, error.reason)
        }
    }
}

/// `panel`: nyitva adott beállító ablak (`avatar` / `password`) – szkript nélkül a gombok ide visznek (`?tab=ava` / `?tab=pw`); hibás
/// jelszócserénél a jelszó ablaka nyitva marad.
private func accountPage(user: User, stored: Bool, settings: SiteSettings, csrf: String, notice: String? = nil, problem: String? = nil,
                         panel: String? = nil, google: Bool = false, inbox: AccountInbox = AccountInbox()) -> Response {
    // Az avatar és szín, a megjeleníthető név és a Google-fiók egy ablakban (Profilom, 2026-12-14).
    let panel = panel.map { ["avatar", "name", "google"].contains($0) ? "profile" : $0 }
    let explicitColor = settings.preferences?[user.name]?.color
    let color = settings.color(for: user.name)
    let avatar = settings.preferences?[user.name]?.avatar ?? 1
    let photo = settings.photoAddress(of: user.name)
    let displayName = settings.preferences?[user.name]?.displayName
    let notices = ["avatar": "Az avatar elmentve.", "photo": "A Google-profilkép lett az avatarod.", "color": "A szín elmentve.", "name": "A név elmentve.", "google": "A Google-fiók összekötve: ezzel is be tudsz lépni.",
                   "google-off": "A Google-fiók leválasztva; jelszóval tudsz belépni.", "password": "Az új jelszó elmentve; a többi eszközön újra be kell jelentkezni."]
    let message = problem.map { "<p class=\"error\" role=\"alert\">\(escaped($0))</p>" }
        ?? notice.flatMap { notices[$0] }.map { "<p class=\"account-notice\" role=\"status\">\(escaped($0))</p>" } ?? ""
    let roles: [Role: String] = [.admin: "adminisztrátor", .editor: "szerkesztő", .guest: "vendég"]
    // Felül a profil: nagy avatar, név, szerepkör; mellette a két beállítás gombja (felugró ablak – szkript nélkül a gomb
    // a `?panel=` címre visz, ott az ablak nyitva jön) és az olvasatlanok száma.
    func dialog(_ id: String, _ title: String, _ content: String) -> String {
        """
        <dialog class="panel account-dialog" id="account-\(id)" aria-labelledby="account-\(id)-title"\(panel == id ? " open" : "")>
          <header class="account-dialog-head panel-head"><a class="panel-close" href="/account" data-dialog-close aria-label="Bezárás" title="Bezárás (Esc)">\(uiIcon("close"))</a>\
        <h2 id="account-\(id)-title">\(title)</h2></header>
          \(panel == id ? message : "")
          \(content)
        </dialog>
        """
    }
    var actions = "", dialogs = ""
    if stored {
        // A Google-fiókhoz kötött fióknak lehet, hogy nincs ismert jelszava (véletlen értékkel jött létre): ott a jelenlegi
        // jelszó elhagyható (Model.swift changeOwnPassword).
        let currentField = user.google == nil
            ? "<label>Jelenlegi jelszó<input name=\"current\" type=\"password\" autocomplete=\"current-password\" required></label>"
            : "<label>Jelenlegi jelszó <small class=\"muted\">(ha van; Google-fiókkal elhagyható)</small><input name=\"current\" type=\"password\" autocomplete=\"current-password\"></label>"
        actions = """
            <div class="account-actions">
              <a class="button" href="/account?tab=pro" data-dialog="account-profile">\(avatarMarkup(avatar, color: color, photo: photo, classes: "avatar-symbol account-action-avatar"))Profilom</a>
              <a class="button" href="/account?tab=pw" data-dialog="account-password">\(uiIcon("lock"))Jelszó módosítása</a>
              <a class="button" href="/account/mcp">AI-hozzáférés (MCP)</a>
            </div>
            """
        // Profilom: egy ablak három részlettel (avatar és szín, megjeleníthető név, Google-fiók).
        let googlePart = !(google || user.google != nil) ? "" : "<h3>Google-fiók</h3>" + (user.google.map { email in """
            <p>Összekötve: <strong>\(escaped(email))</strong>. Ezzel a Google-fiókkal jelszó nélkül is be tudsz lépni, és a profilképe az avatarod (ha nem választasz helyette ikont).</p>
            <form method="post" action="/account/google-unlink" class="stack">
              \(csrfInput(csrf))
              <input type="text" name="username" autocomplete="username" value="\(escaped(user.name))" hidden>
              <label>Jelenlegi jelszó<input name="current" type="password" autocomplete="current-password" required></label>
              <p class="muted account-hint">Leválasztás után csak jelszóval tudsz belépni. Ha még nincs jelszavad (Google-lal jött létre a fiókod), előbb állíts be egyet.</p>
              <button class="button danger" type="submit">Leválasztás</button>
            </form>
            """ } ?? """
            <p>Nincs Google-fiók összekötve. Összekötés után a Google-fiókoddal jelszó nélkül is be tudsz lépni, a profilképe lesz az avatarod; az e-mail-címed a Google-fiókból jön.</p>
            <a class="button primary" href="/account/google">Google-fiók összekötése</a>
            """)
        dialogs = dialog("profile", "Profilom", """
                <h3>Avatar és szín</h3>
                \(appearanceForms(name: user.name, avatar: photo == nil ? avatar : 0, color: color, explicitColor: explicitColor, csrf: csrf, base: "/account",
                                   photo: user.google == nil ? nil : (photo != nil, user.googlePicture != nil)))
                <h3>Megjeleníthető név</h3>
                <form method="post" action="/account/name" class="stack">
                  \(csrfInput(csrf))
                  <label>Név <small class="muted">(a felhasználónév mellett látszik, pl. a jelenlévők között)</small>\
                <input name="displayName" type="text" autocomplete="name" maxlength="\(WorksheetStore.displayNameLimit)" value="\(escaped(displayName ?? ""))" placeholder="\(escaped(user.name))"></label>
                  <p class="muted account-hint">Bejelentkezéshez, említéshez (@\(escaped(user.name))) továbbra is a felhasználónév kell. Üresen hagyva törlődik.</p>
                  <button class="button primary" type="submit">\(uiIcon("save"))Mentés</button>
                </form>
                \(googlePart)
                """)
            + dialog("password", "Jelszó módosítása", """
                <form method="post" action="/account/password" class="stack">
                  \(csrfInput(csrf))
                  <input type="text" name="username" autocomplete="username" value="\(escaped(user.name))" hidden>
                  \(currentField)
                  <label>Új jelszó<input name="password" type="password" autocomplete="new-password" minlength="10" maxlength="72" required></label>
                  <label>Új jelszó még egyszer<input name="confirm" type="password" autocomplete="new-password" minlength="10" maxlength="72" required></label>
                  <p class="muted account-hint">10–72 karakter. A csere után a többi eszközön újra be kell jelentkezni.</p>
                  <button class="button primary" type="submit">\(uiIcon("save"))Jelszó mentése</button>
                </form>
                """)
    } else {
        actions = "<p class=\"muted\">Ehhez a belépéshez (tesztmód) nem tartozik tárolt fiók, így nincs mit beállítani.</p>"
    }
    // A számlálók gombok (2026-12-14): a megnyomás olvasottá teszi a csoportot (POST /account/read); nullánál tiltott.
    func stat(_ count: Int, _ label: String, _ what: String, _ highlight: Bool = false) -> String {
        """
        <li><form method="post" action="/account/read">\(csrfInput(csrf))<input type="hidden" name="what" value="\(what)">\
        <button class="account-stat\(highlight && count > 0 ? " is-highlight" : "")" type="submit"\(count == 0 ? " disabled" : "") \
        title="\(count == 0 ? "Nincs olvasatlan" : "Olvasottnak jelöli")"><strong>\(count)</strong> \(label)</button></form></li>
        """
    }
    let profile = """
        <section class="panel account-profile">
          <div class="account-identity">
            \(avatarMarkup(avatar, color: color, photo: photo, classes: "avatar-symbol account-big-avatar"))
            <div>
              <h2>\(escaped(displayName ?? user.name))</h2>
              <p class="muted">\(displayName == nil ? "" : escaped(user.name) + " · ")\(roles[user.role] ?? user.role.rawValue)\(user.google.map { " · Google-fiók: " + escaped($0) } ?? "")</p>
            </div>
          </div>
          <ul class="account-stats" aria-label="Olvasatlanok a projektjeidben">
            \(stat(inbox.unseen, "olvasatlan Log-bejegyzés", "log"))\(stat(inbox.direct, "neked szól", "direct", true))\(stat(inbox.mentions, "olvasatlan említés", "mentions", true))
          </ul>
          \(actions)
          \(panel == nil || problem == nil ? message : "")
          \(dialogs)
        </section>
        """
    // Projektek: amelyekben létrehozó vagy szerkesztő – két csoportban, vonallal elválasztva. Blokkonként a projekt főlapjának
    // kártyája (az oldaltérképre visz), alatta az olvasatlan Log-bejegyzések (a projekt Logjában nyílnak) és a csevegések
    // olvasatlan említései (a lap szerkesztőjében, nyitott csevegővel).
    let times = DateFormatter()
    times.locale = Locale(identifier: "hu_HU")
    times.dateFormat = "MMM d. HH:mm"
    func block(_ project: AccountInbox.Project) -> String {
        let key = WorksheetPath.encodeSegment(project.key)
        let card = """
            <a class="sub-preview preview-link account-project-card" href="/\(key)/?map">
              <strong><span aria-hidden="true">• </span>\(escaped(project.title))</strong>
              \(thumbnailFrame(project.main, revision: project.revision, stamp: project.thumbnail, picture: project.picture))
            </a>
            """
        let ticketCount = project.tickets.count + project.more
        let tickets = project.tickets.isEmpty ? "<p class=\"muted\">Nincs olvasatlan bejegyzés.</p>"
            : "<ol class=\"track-list\">\(project.tickets.map { trackRowHTML($0, project.context) }.joined())</ol>"
            + (project.more > 0 ? "<p class=\"muted account-more\"><a href=\"/\(key)/?log&amp;from=\(encodeQuery("/account"))\">… és még \(project.more) bejegyzés a Logban</a></p>" : "")
        let allMentions = project.mentions
        let mentionCount = allMentions.count
        // Projektenként legfeljebb 3 említés (a legutóbbiak, a projekt csevegésére mutatva); a többit „… és még” jelzi.
        let mentionItems = allMentions.prefix(3).map { message in
            let excerpt = message.text.count > 160 ? String(message.text.prefix(160)) + "…" : message.text
            return """
                <li><a href="/\(key)/?map#sitemap-chat"><span class="account-mention-head"><strong>\(escaped(message.author))</strong> · <time datetime="\(ISO8601DateFormatter().string(from: message.time))">\(times.string(from: message.time))</time></span>\
                <span class="account-mention-text">\(escaped(excerpt))</span></a></li>
                """
        }.joined()
        let moreMentions = allMentions.count - min(3, allMentions.count)
        let mentions = allMentions.isEmpty ? "<p class=\"muted\">Nincs olvasatlan említés.</p>"
            : "<ul class=\"account-mentions\">\(mentionItems)</ul>" + (moreMentions > 0 ? "<p class=\"muted account-more\">… és még \(moreMentions) említés</p>" : "")
        return """
            <article class="account-project">
              \(card)
              <h4>\(uiIcon("list"))Log <small class="muted">\(ticketCount)</small></h4>
              \(tickets)
              <h4>\(uiIcon("comment"))Említések a csevegésben <small class="muted">\(mentionCount)</small></h4>
              \(mentions)
            </article>
            """
    }
    let own = inbox.projects.filter(\.owner), shared = inbox.projects.filter { !$0.owner }
    func group(_ title: String, _ projects: [AccountInbox.Project], empty: String) -> String {
        "<section class=\"account-project-group\"><h2>\(title) <small class=\"muted\">\(projects.count)</small></h2>"
            + (projects.isEmpty ? "<p class=\"muted\">\(empty)</p>" : "<div class=\"account-projects\">\(projects.map(block).joined())</div>") + "</section>"
    }
    let projectsSection = """
        <div class="account-project-groups">
          \(group("Saját projektek", own, empty: "Még nem hoztál létre projektet."))
          <hr class="account-rule">
          \(group("Szerkesztőként", shared, empty: "Más projektjébe még nem hívtak meg szerkesztőnek."))
        </div>
        """
    return htmlPage(title: "Fiókom", body: """
        \(siteHeader(user: user, csrf: csrf))
        <script type="module" src="/inplace-forms.js?v=2"></script>
        <script type="module" src="/account.js?v=5"></script>
        <main class="shell account-page" data-inplace=".account-profile, .site-header .account">
          <h1>Fiókom</h1>
          \(profile)
          \(projectsSection)
        </main>
        """)
}

private struct LinkPreviewShutdown: LifecycleHandler {
    let previews: LinkPreviews
    func shutdownAsync(_ application: Application) async { await previews.shutdown() }
}

/// A projekt weboldalainak engedélye az űrlapból: a gyorsgomb `value` mezője (nevek vesszővel), vagy a részletes űrlap
/// bejelölt `may-<név>` négyzetei.
private func webPermissionNames(_ req: Request) throws -> String {
    let fields = try req.content.decode([String: String].self)
    return fields["value"] ?? WebPermission.allCases.filter { fields["may-" + $0.rawValue] != nil }.map(\.rawValue).joined(separator: ",")
}

/// A projekt engedélye megváltozott: a nyitott szerkesztők élő weboldalai újratöltődnek (az új szabállyal), az oldaltérkép frissül.
private func webPermissionsChanged(_ project: String, store: WorksheetStore, live: Collaboration) async {
    let pages = await Task.detached { store.webScripts.rescan(project: project) }.value
    for page in pages {
        guard let reference = try? WebPresentationReference(page.path.split(separator: "/").dropFirst().joined(separator: "/")) else { continue }
        live.webUpdated(project: project, url: reference.url(in: project), scripts: page.state?.rawValue)
    }
    if let path = try? WorksheetPath([project]) { live.pages.publish(.structure, at: path) }
}

private let webPermissionLabels: [WebPermission: String] = [
    .scripts: "JavaScript", .forms: "Űrlap küldése", .modals: "Párbeszédablak (alert, confirm, prompt)", .popups: "Új lap nyitása",
    .downloads: "Letöltés", .fullscreen: "Teljes képernyő", .assets: "Külső betű, stílus, kép, videó", .libraries: "Külső szkript (CDN, Tailwind)",
    .data: "Adat küldése és lekérése (API)", .frames: "Beágyazott külső oldal"]

/// A projekt beállításának neve: gyorsgomb szerint, vagy felsorolva.
private func webPermissionSummary(_ allowed: WebPermission.Set?) -> String {
    guard let allowed else { return "Nincs beállítva: a weboldalak JavaScript és külső elérés nélkül jelennek meg" }
    if allowed.isEmpty { return "Letiltva: a weboldalak JavaScript és külső elérés nélkül jelennek meg" }
    if allowed == WebPermission.own { return "Belső: JavaScript, űrlap és párbeszédablak, külső forrás nélkül" }
    if allowed == WebPermission.all { return "Minden engedélyezve, külső címek is" }
    return "Egyedi: " + WebPermission.allCases.filter(allowed.contains).compactMap { webPermissionLabels[$0] }.joined(separator: ", ")
}

/// Gyorsgombok: letiltva / belső / minden. `fields`: a rejtett mezők (csrf, projekt vagy művelet).
private func webPermissionPresets(_ allowed: WebPermission.Set?, action: String, fields: String, label: String) -> String {
    func button(_ set: WebPermission.Set, _ text: String, _ title: String) -> String {
        "<button class=\"button small\(allowed == set ? " is-on" : "")\" type=\"submit\" name=\"value\" value=\"\(WebPermission.names(set).joined(separator: ","))\" aria-pressed=\"\(allowed == set)\" title=\"\(title)\">\(text)</button>"
    }
    return """
        <form method="post" action="\(escaped(action))" class="permission-scripts" role="group" aria-label="\(escaped(label))">\(fields)\
        <span class="permission-label">\(uiIcon("code"))Weboldalak</span>\
        \(button([], "letiltva", "A projekt weboldalai JavaScript és külső elérés nélkül jelennek meg"))\
        \(button(WebPermission.own, "belső", "JavaScript, űrlap és párbeszédablak; külső forrás nélkül"))\
        \(button(WebPermission.all, "minden", "Külső címek is: CDN, Tailwind, webbetű, kép, API; új lap, letöltés, teljes képernyő"))</form>
        """
}

/// Részletes űrlap: minden engedély külön négyzet.
private func webPermissionDetails(_ allowed: WebPermission.Set?, action: String, fields: String) -> String {
    func box(_ permission: WebPermission, _ note: String = "") -> String {
        "<label class=\"check\"><input type=\"checkbox\" name=\"may-\(permission.rawValue)\"\(allowed?.contains(permission) == true ? " checked" : "")><span>\(webPermissionLabels[permission] ?? permission.rawValue)\(note.isEmpty ? "" : " <small class=\"muted\">\(note)</small>")</span></label>"
    }
    let needsScripts = "JavaScripttel együtt"
    return """
        <form method="post" action="\(escaped(action))" class="permission-options">\(fields)
          <fieldset><legend>Ezen a szerveren</legend>\(box(.scripts))\(box(.forms))\(box(.modals, needsScripts))\(box(.popups))\(box(.downloads))\(box(.fullscreen))</fieldset>
          <fieldset><legend>Külső címek</legend>\(box(.assets))\(box(.libraries, needsScripts))\(box(.data, needsScripts))\(box(.frames))</fieldset>
          <p class="muted">A projekt minden mostani és későbbi weboldalára érvényes. A szkript az oldal saját fájljait olvashatja, és azt látja, amit a néző az oldalon csinál és beír; külső cím vagy új lap engedélyével ezt ki is viheti. A saját lapján megnyitott oldal engedély nélkül is átléphet külső címre.</p>
          <button class="button small primary" type="submit">\(uiIcon("save"))Mentés</button>
        </form>
        """
}

/// A szerveres renderelő kérései (ServerRaster.swift): a .web oldal átlátszatlan eredetű (sandbox), a betűi és a fájljai
/// CORS-kérésként mennek, a renderelő fejléce miatt előkéréssel (OPTIONS). Az előkérésre (csak ha a renderelő fejlécét
/// kéri) engedély megy; a tényleges válasz csak érvényes, az adott projektre szóló jellel kap CORS-engedélyt (süti nélkül).
private struct RasterCORS: AsyncMiddleware {
    func respond(to request: Request, chainingTo next: any AsyncResponder) async throws -> Response {
        let header = ServerRaster.tokenHeader.lowercased()
        if request.method == .OPTIONS,
           request.headers.first(name: "Access-Control-Request-Headers")?.lowercased().split(separator: ",").contains(where: { $0.trimmingCharacters(in: .whitespaces) == header }) == true {
            let response = Response(status: .noContent)
            response.headers.replaceOrAdd(name: "Access-Control-Allow-Origin", value: "*")
            response.headers.replaceOrAdd(name: "Access-Control-Allow-Headers", value: ServerRaster.tokenHeader)
            response.headers.replaceOrAdd(name: "Access-Control-Allow-Methods", value: "GET")
            response.headers.replaceOrAdd(name: "Access-Control-Max-Age", value: "600")
            return response
        }
        let response = try await next.respond(to: request)
        if let token = request.headers.first(name: ServerRaster.tokenHeader), ServerRaster.shared.grant(token, scope: request.url.path) != nil {
            response.headers.replaceOrAdd(name: "Access-Control-Allow-Origin", value: "*")
        }
        return response
    }
}

/// Automatikus szerveres kép kép nélküli .web dobozokra (a `missingWebPictures` jelzésére): pillanatkép a mentett aloldalról
/// és görgetésről, a dobozhoz kötött vonalak horgonyaival; ha közben senki nem tett rá képet, a dobozra kerül.
private func autoWebPictures(_ path: WorksheetPath, project: String, ids: [String], owner: User, store: WorksheetStore, live: Collaboration?) async {
    guard let origin = ServerRaster.shared.origin else { return }
    for id in ids {
        guard let sheet = try? store.load(path, user: owner, unlocks: []), let node = sheet.nodes.first(where: { $0.id == id }),
              node.webSnapshot == nil, let reference = node.link?.webReference,
              !store.webNeedsNetwork(project: project, reference: reference) else { continue }
        let scale: Double = node.webScale.map { min(2, max(0.25, $0)) } ?? 1
        var anchors: [String] = []
        for edge in sheet.edges {
            if edge.source == id, let anchor = edge.sourceAnchor, !anchor.hasPrefix("@"), !anchors.contains(anchor) { anchors.append(anchor) }
            if edge.target.node == id, let anchor = edge.target.anchor, !anchor.hasPrefix("@"), !anchors.contains(anchor) { anchors.append(anchor) }
        }
        let address = origin.scheme + "://" + origin.host + ":" + String(origin.port) + reference.url(in: project) + (node.webPage ?? "")
        let scroll: [Double] = [node.webScroll?.x ?? 0, node.webScroll?.y ?? 0]
        let job = RasterJob(project: project, url: address, kind: .shot, width: node.width / scale, height: node.height / scale,
                            boxWidth: node.width, boxHeight: node.height, scroll: scroll, anchors: Array(anchors.prefix(64)))
        guard let image = try? await ServerRaster.shared.render(job, user: owner, unlocks: []) else { continue }
        do {
            let version = try store.storeWebSnapshot(path, node: id, image: image.parts[0], anchors: WebScreenshot.Companion.cleaned(image.anchors),
                                                     user: owner, unlocks: [], kind: .shot, server: true)
            var current = try store.load(path, user: owner, unlocks: [])
            guard let index = current.nodes.firstIndex(where: { $0.id == id }), current.nodes[index].webSnapshot == nil else { continue }
            current.nodes[index].webSnapshot = version
            _ = try live?.update(path, sheet: current, user: owner, client: nil, unlocks: [], ownSelections: true)
        } catch {}
    }
}

/// Leálláskor a szerveres renderelő (Chrome-folyamatok) is leáll.
private struct RasterShutdown: LifecycleHandler {
    func shutdownAsync(_ application: Application) async { ServerRaster.shared.shutdown() }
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
extension Request {
    /// Fájl a válaszban, rövid fájlra is érvényes `Range` kéréssel: ha a kért rész vége a fájl végén túl van, az a fájl
    /// vége (RFC 9110 14.1.2); a Vapor 400-at adna rá (a Tallózás a fájl első 64 KiB-ját kéri). Üres fájl egészben megy.
    func streamFile(_ file: URL) async throws -> Response {
        if let range = headers.first(name: .range), range.hasPrefix("bytes="), !range.contains(","),
           let size = (try? file.resourceValues(forKeys: [.fileSizeKey]))?.fileSize {
            let ends = range.dropFirst("bytes=".count).split(separator: "-", omittingEmptySubsequences: false).map { Int($0) }
            if size == 0 { headers.remove(name: .range) }
            else if ends.count == 2, let start = ends[0], let end = ends[1], start < size, end >= size {
                headers.replaceOrAdd(name: .range, value: "bytes=\(start)-\(size - 1)")
            } else if ends.count == 2, ends[0] == nil, let tail = ends[1], tail > size { headers.remove(name: .range) }
        }
        return try await fileio.asyncStreamFile(at: file.path)
    }
}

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

/// Frissítés előtti türelmi idő: a leállás legelső lépése (ezért a `configure` végén regisztrált – a Vapor fordított sorrendben
/// hívja a leállítókat), amíg a HTTP-szerver még fogad kéréseket. A szerkesztők értesülnek az újraindulásról, elküldik a
/// mentetlen változásaikat, és jelzik, hogy végeztek; legfeljebb `limit` ideig vár rájuk (a systemd 30 mp-et ad a leállásra).
struct RestartNotice: LifecycleHandler {
    let live: Collaboration
    var limit: Duration = .seconds(5)

    func shutdownAsync(_ application: Application) async {
        guard live.announceRestart() else { return }
        let deadline = ContinuousClock.now + limit
        // A szerkesztők kérése (mentés, `ready`) legkorábban a hosszú lekérdezésük válasza után jön.
        try? await Task.sleep(for: .milliseconds(200))
        while ContinuousClock.now < deadline, !live.restartSettled() {
            try? await Task.sleep(for: .milliseconds(100))
        }
    }
}

struct SessionsShutdown: LifecycleHandler {
    let sessions: FileSessions
    func shutdownAsync(_ application: Application) async { sessions.flush() }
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

/// A szkript nélküli fájl- és mappaműveletek (oldaltérkép, Fájlok szekció) hibájának oka a visszairányítás címében
/// (`?files=<kód>`): rögzített kódok és szövegek, így a címbe írt szöveg nem kerülhet az oldalra.
/// A .web átnevezésének eredménye: az új hivatkozás és azok a lapok, ahol a link nem frissült (valaki kijelölve tartja a dobozt).
struct WebRenameResult: Content { let reference: String; let failed: [String] }

enum FileFailure: String {
    case taken, invalid, extensionChange = "extension", type, large, empty, denied, missing, inside, busy, other = "error"

    init(_ error: any AbortError) {
        switch error.status {
        case .conflict: self = .taken
        case .badRequest: self = .invalid
        case .unprocessableEntity: self = .extensionChange
        case .unsupportedMediaType: self = .type
        case .payloadTooLarge: self = .large
        case .forbidden, .locked: self = .denied
        case .notFound, .gone: self = .missing
        case .preconditionFailed: self = .inside
        default: self = .other
        }
    }

    var message: String {
        switch self {
        case .taken: "A fájlművelet nem sikerült: ilyen nevű fájl vagy mappa már van ebben a mappában."
        case .invalid: "A fájlművelet nem sikerült: a név nem használható (üres, nincs benne betű vagy számjegy, vagy tiltott karaktert tartalmaz)."
        case .extensionChange: "A fájlművelet nem sikerült: a fájl kiterjesztése nem változtatható meg."
        case .type: "A feltöltés nem sikerült: a fájltípus nem támogatott, vagy a tartalom eltér a kiterjesztéstől."
        case .large: "A feltöltés nem sikerült: űrlappal fájlonként legfeljebb 12 MiB tölthető fel (szkripttel, a fájlválasztóval vagy ráhúzással 4 GiB)."
        case .empty: "Nincs kiválasztott fájl."
        case .denied: "A fájlművelet nem sikerült: ehhez nincs jogod, vagy a lap szerkesztése zárolt."
        case .missing: "A fájlművelet nem sikerült: a fájl vagy mappa már nem található (közben átnevezték vagy lomtárba került)."
        case .inside: "Az áthelyezés nem sikerült: a mappa nem tehető önmagába vagy a saját almappájába."
        case .busy: "Az átnevezés megtörtént, de néhány lapon a link nem frissült: valaki éppen kijelölve tartja a dobozt (a régi néven maradt)."
        case .other: "A fájlművelet nem sikerült (pl. foglalt vagy érvénytelen név, túl nagy fájl)."
        }
    }
}

/// Csevegés-keret a WebSocketre (`{"chat": …}`, ISO 8601 dátumokkal).
private func chatFrame<T: Encodable>(_ chat: T) throws -> String {
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    return String(decoding: try encoder.encode(["chat": chat]), as: UTF8.self)
}
