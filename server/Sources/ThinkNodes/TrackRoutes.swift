import Foundation
import ThinkCore
import ThinkTrack
import Vapor

/// A napló (ThinkTrack) szerveroldali illesztése: oldal (`/<projekt>/log`), API (`/api/track/<projekt>…`) és élő
/// értesítés (`/api/track-live` WebSocket). A jogokat a munkalap-tároló adja (WorksheetStore.trackAccess); a napló
/// adatai a projekt mappájában, a `.log/` alatt vannak.
///
/// Értesítés két módon, mindkettő csak tényleges változáskor küld, és csak az érintetteknek (nyugalomban nincs forgalom
/// és nincs időzítő):
/// - projektenként (a Log oldal, a szerkesztő): a lap felsorolja a projekteket, a szerver projektenként küld;
/// - postafiókkal (a főoldal): a felhasználó postafiókja (TrackInbox) a nem nulla számlálókat tartja projektenként, így
///   a főoldal egyetlen feliratkozással kapja az összeset, és egyetlen projekt naplóját sem kell betölteni hozzá.
final class TrackLive: @unchecked Sendable {
    let store: WorksheetStore
    let track = TrackStore()
    let inbox: TrackInbox
    private let lock = NSLock()
    private var subscribers: [ObjectIdentifier: Subscriber] = [:]

    private struct Subscriber {
        let socket: WebSocket
        let user: String?
        let session: String?
        let unlocks: Set<String>
        /// Az utolsó feldolgozott feliratkozás ideje (legfeljebb másodpercenként egy, docs/AUDIT.md K2) és a várakozó.
        var subscribed = Date.distantPast
        var pending: (any Sendable)?
        var projects: [String: TrackAccess] = [:]
        var inbox = false
    }

    private struct InboxNotice: Encodable {
        /// projekt → számláló; nulla = kikerült.
        let inbox: [String: TrackCounts]
        /// Igaz: a teljes postafiók (a korábbi tételek törlendők); hamis: csak a változott tételek.
        let full: Bool
    }

    private struct Notice: Encodable {
        let project: String
        let rev: Int
        let unseen: Int
        let direct: Int
    }

    /// Kérés-korlátozás (docs/AUDIT.md K2): írás 30 / perc (10-es löket), saját állapot (látta, kilépés) 120 / perc.
    let writes = TrackRateLimiter(perMinute: 30, burst: 10)
    let personal = TrackRateLimiter(perMinute: 120, burst: 30)

    /// További engedett eredetek a WebSockethez (fordított proxy mögött, ha a `Host` eltér a böngészőétől):
    /// `THINKNODES_PUBLIC_ORIGIN`, vesszővel elválasztva, pl. `https://thinknodes.example.org`.
    let allowedOrigins: Set<String>

    init(store: WorksheetStore) {
        self.store = store
        allowedOrigins = Set((ProcessInfo.processInfo.environment["THINKNODES_PUBLIC_ORIGIN"] ?? "").split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces).lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "/")) }
            .filter { !$0.isEmpty })
        inbox = TrackInbox(directory: store.dataRoot.appendingPathComponent(".log-inbox", isDirectory: true))
        track.onChange = { [weak self] change in self?.changed(change) }
    }

    /// Minden élő kapcsolat bontása (jog- vagy fiókváltozás után, docs/AUDIT.md K4): a lapok újracsatlakoznak, és a
    /// szerver a munkamenet szerint újra megállapítja, mit láthatnak.
    func dropConnections() {
        let sockets = lock.withLock { subscribers.values.map(\.socket) }
        for socket in sockets { _ = socket.close(code: .goingAway) }
    }

    /// Kijelentkezéskor a munkamenet kapcsolatai bomlanak.
    func endSession(_ id: String?) {
        guard let id else { return }
        let sockets = lock.withLock { subscribers.values.filter { $0.session == id }.map(\.socket) }
        for socket in sockets { _ = socket.close(code: .goingAway) }
    }

    func flush() {
        track.flush()
        inbox.flush()
    }

    // MARK: Értesítés

    private func changed(_ change: TrackChange) {
        let targets = lock.withLock {
            subscribers.values.compactMap { subscriber -> (WebSocket, TrackAccess)? in
                guard let access = subscriber.projects[change.project.key], access.project.directory == change.project.directory else { return nil }
                if let personal = change.personal, subscriber.user != personal { return nil }
                return (subscriber.socket, access)
            }
        }
        for (socket, access) in targets { notify(socket, access) }
        updateInboxes(change)
    }

    /// A postafiókok frissítése: saját változásnál csak a felhasználóé, egyébként a projekt tagjaié és az adminoké. Csak a
    /// ténylegesen változott tételek mennek ki, és csak a főoldalt figyelő lapoknak.
    private func updateInboxes(_ change: TrackChange) {
        let users = change.personal.map { [$0] } ?? ((try? store.trackAudience(change.project.key))?.users ?? [])
        guard !users.isEmpty, let counts = try? track.counts(change.project, users: users) else { return }
        var touched: [String: TrackCounts] = [:]
        for (user, count) in counts where inbox.update(user, project: change.project.key, counts: count) { touched[user] = count }
        guard !touched.isEmpty else { return }
        let targets = lock.withLock { subscribers.values.filter { $0.inbox && $0.user.map { touched[$0] != nil } == true } }
        for subscriber in targets {
            guard let user = subscriber.user, let count = touched[user] else { continue }
            send(subscriber.socket, InboxNotice(inbox: [change.project.key: count], full: false))
        }
    }

    /// A felhasználó postafiókja a főoldalnak. Ha még nincs, egyszer felépül a neki látható projektekből (ez az egyetlen
    /// alkalom, amikor minden projekt naplója betöltődik); a már nem látható projektek kikerülnek belőle.
    private func inboxEntries(user: User, unlocks: Set<String>) -> [String: TrackCounts] {
        var entries: [String: TrackCounts]
        if let stored = inbox.entries(user.name) {
            entries = stored
        } else {
            entries = [:]
            for (path, _) in (try? store.list(user: user, rootsOnly: true, unlocks: unlocks)) ?? [] {
                guard let access = try? store.trackAccess(path.parts[0], user: user, unlocks: unlocks),
                      let counts = try? track.counts(access.project, rights: access.rights), counts.unseen > 0 else { continue }
                entries[access.project.key] = counts
            }
            inbox.replace(user.name, entries)
        }
        for project in entries.keys where (try? store.trackAccess(project, user: user, unlocks: unlocks)) == nil {
            entries[project] = nil
            inbox.remove(user.name, project: project)
        }
        return entries
    }

    private func send<T: Encodable>(_ socket: WebSocket, _ value: T) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        socket.send(String(decoding: data, as: UTF8.self))
    }

    private func notify(_ socket: WebSocket, _ access: TrackAccess) {
        guard let status = try? track.status(access.project, rights: access.rights),
              let data = try? JSONEncoder().encode(Notice(project: access.project.key, rev: status.rev,
                                                          unseen: status.counts.unseen, direct: status.counts.direct)) else { return }
        socket.send(String(decoding: data, as: UTF8.self))
    }

    // MARK: Útvonalak

    func register(_ app: RoutesBuilder) {
        let store = self.store, track = self.track

        @Sendable func access(_ req: Request, parameter: String = "project") async throws -> (TrackAccess, SessionInfo) {
            let identity = try session(req, store: store)
            guard let project = req.parameters.get(parameter) else { throw Abort(.badRequest) }
            let access = try await req.application.threadPool.runIfActive {
                try store.trackAccess(project, user: identity.user, unlocks: identity.unlocks)
            }
            return (access, identity)
        }
        @Sendable func run<T: Encodable & Sendable>(_ req: Request, _ work: @escaping @Sendable () throws -> T) async throws -> Response {
            let value = try await req.application.threadPool.runIfActive {
                do { return try work() } catch let error as TrackError { throw Self.abort(error) }
            }
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            let response = Response(headers: ["Content-Type": "application/json; charset=utf-8", "Cache-Control": "no-store",
                                              "X-Content-Type-Options": "nosniff"])
            response.body = .init(data: try encoder.encode(value))
            return response
        }

        // A projekt Logja: `/<projekt>/log`. A paraméter neve a `…/web/<név>` útvonalakéval egyezik (Server.swift), mert
        // egy szinten csak egy paraméter-ág lehet; a `log` allapnév foglalt (WorksheetPath), így munkalappal nem ütközik.
        app.get(":web-parent-0", "log") { req async throws -> Response in
            let (access, identity) = try await access(req, parameter: "web-parent-0")
            let project = access.project.key
            let back = Self.returnAddress(req.query[String.self, at: "from"], project: project)
            return htmlPage(title: "Log · \(project)", body: """
                \(siteHeader(path: project, project: project, user: identity.user, csrf: identity.csrf))
                <main class="shell track-page" id="track" data-project="\(escaped(project))" data-csrf="\(identity.csrf ?? "")" data-back="\(escaped(back))">
                  <noscript>A naplóhoz JavaScript szükséges.</noscript>
                </main>
                <script defer src="/vendor/commonmark.js"></script>
                <script type="module" src="/log.js?v=10"></script>
                """)
        }

        struct Person: Encodable, Sendable {
            let color: String
            let avatar: Int
        }
        struct Listing: Encodable, Sendable {
            let snapshot: TrackSnapshot
            let members: [String]
            /// A tagok és a listában szereplő szerzők színe és avatarja (a beállításokból).
            let people: [String: Person]
        }
        app.get("api", "track", ":project") { req async throws -> Response in
            let (access, _) = try await access(req)
            let since = req.query[Int.self, at: "since"]
            return try await run(req) {
                var snapshot = try track.snapshot(access.project, rights: access.rights, since: since)
                let settings = try store.settings()
                // A tagok (és az adminok) neve, valamint a csoportok tagsága csak írási joggal megy ki (docs/AUDIT.md K1):
                // nyilvános projekt olvasója, névtelen látogató ne derítse fel a fiókneveket.
                let writer = access.rights.write && access.rights.user != nil
                if !writer { snapshot.groups = snapshot.groups.map { TrackGroup(name: $0.name, members: []) } }
                var names = writer ? Set(access.members) : []
                for ticket in snapshot.tickets {
                    names.insert(ticket.author)
                    if let name = ticket.lastCommenter { names.insert(name) }
                    if let name = ticket.assignee { names.insert(name) }
                }
                if let me = access.rights.user { names.insert(me) }
                let people = Dictionary(uniqueKeysWithValues: names.map {
                    ($0, Person(color: settings.color(for: $0), avatar: settings.preferences?[$0]?.avatar ?? 1))
                })
                return Listing(snapshot: snapshot, members: writer ? access.members : [], people: people)
            }
        }
        app.get("api", "track", ":project", "ticket", ":id") { req async throws -> Response in
            let (access, _) = try await access(req)
            guard let id = req.parameters.get("id") else { throw Abort(.badRequest) }
            return try await run(req) { try track.ticket(access.project, id: id, rights: access.rights) }
        }
        app.get("api", "track", ":project", "search") { req async throws -> Response in
            let (access, _) = try await access(req)
            let query = String((req.query[String.self, at: "q"] ?? "").prefix(500))
            let trash = req.query[Bool.self, at: "trash"] == true
            return try await run(req) { try track.search(access.project, query: query, rights: access.rights, includeTrash: trash) }
        }
        struct Tagged: Encodable, Sendable {
            let tag: String
            let tickets: [TicketSummary]
            let boxes: [TaggedBox]
        }
        app.get("api", "track", ":project", "tag", ":tag") { req async throws -> Response in
            let (access, identity) = try await access(req)
            guard let raw = req.parameters.get("tag"), let tag = TrackText.normalizedTag(raw) else { throw Abort(.badRequest) }
            return try await run(req) {
                Tagged(tag: tag, tickets: try track.tagged(access.project, tag: tag, rights: access.rights),
                       boxes: try store.taggedBoxes(access.project.key, tag: tag, user: identity.user, unlocks: identity.unlocks))
            }
        }
        app.on(.POST, "api", "track", ":project", body: .collect(maxSize: "512kb")) { req async throws -> Response in
            let (access, _) = try await access(req)
            try verify(req, token: req.headers.first(name: "X-CSRF-Token"))
            let request = try req.content.decode(TrackRequest.self)
            let limiter = ["seen", "unread", "readAll", "leave"].contains(request.action) ? self.personal : self.writes
            guard limiter.allow(access.rights.user ?? req.remoteAddress?.ipAddress ?? "?") else {
                throw Abort(.tooManyRequests, reason: "Túl sok művelet rövid idő alatt; várj egy kicsit.")
            }
            return try await run(req) { try track.perform(access.project, request, rights: access.rights, members: access.members) }
        }

        // Élő értesítés. Az első üzenet: {"csrf": "…", "projects": ["a", "b"]} és / vagy {"inbox": true}. Projektenként
        // egy sor ({project, rev, unseen, direct}), a postafiókból {inbox: {projekt: {unseen, direct}}, full}; azonnal,
        // majd csak változáskor. Más eredetű lap nem csatlakozhat (Origin), és a CSRF-token is kell.
        let origins = allowedOrigins
        app.webSocket("api", "track-live", maxFrameSize: 16_384, shouldUpgrade: { req in
            let allowed = Self.sameOrigin(origin: req.headers.first(name: .origin), host: req.headers.first(name: .host),
                                          allowed: origins)
            return req.eventLoop.makeSucceededFuture(allowed ? [:] : nil)
        }) { [weak self] req, socket in
            guard let self, let identity = try? session(req, store: store), let csrf = identity.csrf else { _ = socket.close(); return }
            let key = ObjectIdentifier(socket)
            self.lock.withLock {
                self.subscribers[key] = Subscriber(socket: socket, user: identity.user?.name, session: req.session.id?.string, unlocks: identity.unlocks)
            }
            socket.onClose.whenComplete { [weak self] _ in self?.lock.withLock { _ = self?.subscribers.removeValue(forKey: key) } }
            struct Subscribe: Decodable { let csrf: String; let projects: [String]?; let inbox: Bool? }
            /// Feliratkozás feldolgozása: legfeljebb másodpercenként egy és legfeljebb 50 projekt (docs/AUDIT.md K2). A túl
            /// sűrű üzenet nem vész el: a legutóbbi a másodperc leteltével kerül sorra.
            @Sendable func handle(_ message: Subscribe) {
                let now = Date()
                let wait = self.lock.withLock { () -> TimeInterval? in
                    guard let last = self.subscribers[key]?.subscribed else { return nil }
                    let elapsed = now.timeIntervalSince(last)
                    if elapsed >= 1 { self.subscribers[key]?.subscribed = now; return 0 }
                    let scheduled = self.subscribers[key]?.pending != nil
                    self.subscribers[key]?.pending = message
                    return scheduled ? nil : 1 - elapsed
                }
                guard let wait else { return }
                if wait > 0 {
                    Task {
                        try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
                        guard let next = self.lock.withLock({ () -> Subscribe? in
                            defer { self.subscribers[key]?.pending = nil }
                            return self.subscribers[key]?.pending as? Subscribe
                        }) else { return }
                        handle(next)
                    }
                    return
                }
                let names = Array(Set(message.projects ?? [])).prefix(50)
                if message.inbox == true, let user = identity.user {
                    Task {
                        guard let entries = try? await req.application.threadPool.runIfActive({ self.inboxEntries(user: user, unlocks: identity.unlocks) })
                        else { return }
                        self.lock.withLock { self.subscribers[key]?.inbox = true }
                        self.send(socket, InboxNotice(inbox: entries, full: true))
                    }
                }
                guard !names.isEmpty else { return }
                Task {
                    let granted = (try? await req.application.threadPool.runIfActive {
                        names.compactMap { try? store.trackAccess($0, user: identity.user, unlocks: identity.unlocks) }
                    }) ?? []
                    self.lock.withLock {
                        self.subscribers[key]?.projects = Dictionary(granted.map { ($0.project.key, $0) }, uniquingKeysWith: { a, _ in a })
                    }
                    for access in granted {
                        try? await req.application.threadPool.runIfActive { self.notify(socket, access) }
                    }
                }
            }
            socket.onText { socket, text in
                guard let message = try? JSONDecoder().decode(Subscribe.self, from: Data(text.utf8)), message.csrf == csrf else {
                    _ = socket.close(code: .policyViolation)
                    return
                }
                handle(message)
            }
        }
    }

    /// A „Vissza” gomb célja: a hívó munkalap (szerkesztő vagy megtekintő) a `from` paraméterből, ha a projekten belüli
    /// helyi cím; egyébként a projekt megtekintője.
    static func returnAddress(_ from: String?, project: String) -> String {
        let encoded = project.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? project
        let fallback = "/" + encoded
        guard let from, !from.contains("//"), !from.contains(":"), !from.contains("\\"), !from.contains("?"), !from.contains("#") else { return fallback }
        let owned = [project, encoded].contains { name in
            ["/", "/edit/"].contains { prefix in from == prefix + name || from.hasPrefix(prefix + name + "/") }
        }
        return owned ? from : fallback
    }

    /// A WebSocket csak azonos eredetű lapról csatlakozhat: ha van `Origin`, a gépneve és a portja egyezzen a `Host`-tal.
    /// `Origin` nélkül (nem böngésző) engedett; ilyenkor is kell az első üzenetben a munkamenet CSRF-tokenje.
    static func sameOrigin(origin: String?, host: String?, allowed: Set<String> = []) -> Bool {
        guard let origin else { return true }
        if allowed.contains(origin.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "/"))) { return true }
        guard let url = URLComponents(string: origin), let originHost = url.host?.lowercased(), !originHost.isEmpty else { return false }
        return (host ?? "").lowercased() == originHost + (url.port.map { ":\($0)" } ?? "")
    }

    static func abort(_ error: TrackError) -> Abort {
        switch error {
        case .notFound: Abort(.notFound)
        case .unauthorized: Abort(.unauthorized, reason: "A művelethez jelentkezz be.")
        case .forbidden(let reason): Abort(.forbidden, reason: reason)
        case .invalid(let reason): Abort(.unprocessableEntity, reason: reason)
        case .tooLarge(let reason): Abort(.payloadTooLarge, reason: reason)
        }
    }
}

/// Leállításkor a függő index- és olvasottság-írások lemezre kerülnek.
struct TrackShutdown: LifecycleHandler {
    let track: TrackLive
    func shutdown(_ application: Application) { track.flush() }
}
