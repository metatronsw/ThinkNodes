import Foundation
import ThinkCore
import ThinkMcp
import ThinkTrack
import Vapor

/// A napló (ThinkTrack) szerveroldali illesztése: oldal (`/<projekt>/?log`), API (`/api/track/<projekt>…`) és élő
/// értesítés (`/api/track-live` WebSocket). A jogokat a munkalap-tároló adja (WorksheetStore.trackAccess); a napló
/// adatai a projekt mappájában, a `.log/` alatt vannak.
///
// MARK: A Log sora – egyetlen helyen (a Log oldala és az oldaltérkép is ezt a HTML-t használja)

/// Amiből egy sor készül: a kérő olvasatlanjai, a személyek színe és avatarja, a csoportok és a kérő neve.
struct TrackRowContext: Sendable {
    struct Person: Encodable, Sendable {
        let color: String
        let avatar: Int
        /// A Google-profilkép címe: csak bejelentkezett nézőnek (a vendég az ikont látja).
        var photo: String? = nil

        /// A beállításokból; `photos`: a néző be van jelentkezve.
        init(color: String, avatar: Int, photo: String? = nil) { self.color = color; self.avatar = avatar; self.photo = photo }
        init(_ name: String, settings: SiteSettings?, photos: Bool) {
            self.init(color: settings?.color(for: name) ?? "#888888", avatar: settings?.preferences?[name]?.avatar ?? 1,
                      photo: photos ? settings?.photoAddress(of: name) : nil)
        }
    }
    var unseen: Set<String>
    var people: [String: Person]
    var groups: [TrackGroup]
    var me: String?
    /// A sor linkje: `linkBase + "#<sorszám>"` (a Log oldalán üres: az oldalon belüli ugrás; máshol `/<projekt>/?log`).
    var linkBase = ""
    var today = String(ISO8601DateFormatter().string(from: Date()).prefix(10))
    var now = Date()
}

private let trackStatusNames: [TicketStatus: String] = [.open: "Nyitott", .progress: "Folyamatban", .done: "Elvégezve", .approved: "Jóváhagyva", .inactive: "Inaktív"]
private let trackReactionSigns: [(String, String)] = [("like", "👍"), ("dislike", "👎"), ("heart", "❤️"), ("laugh", "😄"), ("wow", "😮"), ("sad", "😢"),
                                                      ("party", "🎉"), ("question", "❓"), ("exclaim", "❗")]

/// Mennyi ideje: „most”, „5 perce”, „3 órája”, „2 napja”, egy hétnél régebbinél a dátum. (A Log oldalán a böngésző a
/// `<time datetime>` alapján frissíti, hogy nyitva hagyott lapon se maradjon régi.)
func trackAgoText(_ date: Date, now: Date = Date()) -> String {
    let seconds = now.timeIntervalSince(date)
    if seconds < 60 { return "most" }
    if seconds < 3600 { return "\(Int(seconds / 60)) perce" }
    if seconds < 86400 { return "\(Int(seconds / 3600)) órája" }
    if seconds < 86400 * 7 { return "\(Int(seconds / 86400)) napja" }
    let format = DateFormatter()
    format.locale = Locale(identifier: "hu_HU")
    format.dateFormat = "yyyy. MMM d."
    return format.string(from: date)
}

/// A sor bal oszlopának egy jelzője: ikon (icons.svg) súgóval; `kind`: pin | important | unseen. A Log oldala (log.js) az
/// olvasatlan jelét ugyanezzel a felépítéssel teszi rá / veszi le.
func trackFlag(_ kind: String, _ label: String) -> String {
    let symbol = ["pin": "pin", "important": "star", "unseen": "eye"][kind] ?? kind
    return "<span class=\"track-flag flag-\(kind)\" role=\"img\" title=\"\(label)\" aria-label=\"\(label)\"><svg class=\"ui-icon\" aria-hidden=\"true\" viewBox=\"0 0 24 24\"><use href=\"/icons.svg#\(symbol)\"/></svg></span>"
}

/// Egy ticket sora a listában (`<li class="track-row …">`). Ez az egyetlen sorépítő: a Log oldala a kész HTML-t illeszti
/// be (Public/log.js `row`), az oldaltérkép ugyanezt írja az oldalba (Server.swift sitemapPage). A stílus: app.css `.track-…`.
/// A böngészőben csak az változhat rajta, ami a lap életében változik: az olvasatlan jele, a kijelölés és az eltelt idő.
func trackRowHTML(_ ticket: TicketSummary, _ context: TrackRowContext) -> String {
    let unseen = context.unseen.contains(ticket.id)
    let groupNames = Set(context.groups.map(\.name))
    let mine = Set(context.groups.filter { group in context.me.map(group.members.contains) ?? false }.map(\.name))
    let addressed = Set(ticket.recipients + ticket.mentions + [ticket.assignee].compactMap { $0 })
    let direct = context.me.map { addressed.contains($0) || !addressed.isDisjoint(with: mine) } ?? false
    func person(_ name: String) -> String {
        let info = context.people[name] ?? .init(color: "#888888", avatar: 1)
        // A név színe szkripttel kerül rá (`data-color`): a stílus-attribútumot az oldalak tartalombiztonsági szabálya tiltja.
        return "<span class=\"track-person\" title=\"\(escaped(name))\">\(avatarMarkup(info.avatar, color: info.color, photo: info.photo, classes: "track-avatar"))<span class=\"track-person-name\" data-color=\"\(escaped(info.color))\">\(escaped(name))</span></span>"
    }
    let classes = ["track-row", "kind-" + ticket.kind.rawValue, unseen ? "is-unseen" : "is-read", ticket.pinned ? "is-pinned" : nil, ticket.important ? "is-important" : nil,
                   !ticket.status.isActive ? "is-closed" : nil, ticket.reopened == true && ticket.status.isActive ? "is-reopened" : nil].compactMap { $0 }.joined(separator: " ")
    // Bal oszlop, egymás alatt: a sorszám, majd a jelzők egyforma méretű ikonnal és súgóval – rögzítve, fontos, olvasatlan.
    let side = "<span class=\"track-side\"><span class=\"track-number\">\(ticket.number).</span>"
        + (ticket.pinned ? trackFlag("pin", "Rögzítve") : "") + (ticket.important ? trackFlag("important", "Fontos") : "")
        + (unseen ? trackFlag("unseen", "Olvasatlan") : "") + "</span>"
    // A kivonat a markdown jelei nélkül (félkövér, áthúzás, kód, link).
    let excerpt = ticket.excerpt.replacingOccurrences(of: #"(\*\*|__|~~|`+)"#, with: "", options: .regularExpression)
        .replacingOccurrences(of: #"\[([^\]]*)\]\([^)]*\)"#, with: "$1", options: .regularExpression)
    let stamp = ISO8601DateFormatter().string(from: ticket.updated)
    let exact = DateFormatter()
    exact.locale = Locale(identifier: "hu_HU")
    exact.dateFormat = "yyyy. MM. dd. HH:mm"
    var meta = [person(ticket.author) + (ticket.ai == true ? aiBadge : ""),
                "<time datetime=\"\(stamp)\" title=\"Módosítva: \(exact.string(from: ticket.updated))\">\(trackAgoText(ticket.updated, now: context.now))</time>"]
    if ticket.status != .open { meta.append("<span class=\"track-status status-\(ticket.status.rawValue)\">\(trackStatusNames[ticket.status] ?? ticket.status.rawValue)</span>") }
    if let due = ticket.due, !due.isEmpty {
        let late = ticket.status.isActive && due < context.today
        meta.append("<span class=\"track-due\(late ? " is-late" : "")\" title=\"Határidő\">⏱ \(escaped(due))</span>")
    }
    if let assignee = ticket.assignee { meta.append("<span class=\"track-assignee\" title=\"Felelős\">→ \(person(assignee))</span>") }
    if !ticket.recipients.isEmpty {
        // Címzettek: a csoport 👥 jellel (a tagjai a súgóban, ha a kérő láthatja őket); a kérőnek (vagy a csoportjának) szóló kiemelve.
        let names = ticket.recipients.map { name -> String in
            let group = groupNames.contains(name)
            let members = context.groups.first { $0.name == name }?.members ?? []
            let title = group ? " title=\"Csoport: \(escaped(members.isEmpty ? "—" : members.joined(separator: ", ")))\"" : ""
            return "<span class=\"track-mention\(group ? " is-group" : "")\(name == context.me || mine.contains(name) ? " is-me" : "")\"\(title)>\(group ? "👥 " : "")\(escaped(name))</span>"
        }
        meta.append("<span class=\"track-to\" title=\"Címzettek\">✉ \(names.joined())</span>")
    }
    meta += ticket.tags.prefix(6).map { "<span class=\"track-tag\">#\(escaped($0))</span>" }
    var stats = trackReactionSigns.compactMap { key, sign in (ticket.reactions?[key]).flatMap { $0 > 0 ? "<span class=\"track-stat\">\(sign) \($0)</span>" : nil } }
    if ticket.comments > 0 { stats.append("<span class=\"track-stat\" title=\"\(ticket.comments) hozzászólás\">💬 \(ticket.comments)</span>") }
    if !stats.isEmpty { meta.append("<span class=\"track-stats\">\(stats.joined())</span>") }
    let title = "<strong\(ticket.important ? " class=\"is-important\"" : "")>\(escaped(ticket.title))</strong>"
        + (direct ? "<span class=\"track-direct\" title=\"Neked szól\">@</span>" : "")
    return "<li class=\"\(classes)\" data-ticket=\"\(escaped(ticket.id))\"><a class=\"track-row-link\" href=\"\(escaped(context.linkBase))#\(ticket.number)\">"
        + side
        + "<span class=\"track-row-main\"><span class=\"track-row-title\">\(title)</span>"
        + (excerpt.isEmpty ? "" : "<span class=\"track-excerpt muted\">\(escaped(excerpt))</span>")
        + "<span class=\"track-row-meta\">\(meta.joined())</span></span></a></li>"
}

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
        /// Az utolsó feldolgozott feliratkozás ideje (legfeljebb másodpercenként egy) és a várakozó.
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

    /// Az olvasatlan csevegés-említések száma (minden projektből) a fejléc jelvényéhez; a postafiókkal együtt megy.
    private struct MentionNotice: Encodable {
        let mentions: Int
    }

    private struct Notice: Encodable {
        let project: String
        let rev: Int
        let unseen: Int
        let direct: Int
    }

    /// Kérés-korlátozás: írás 30 / perc (10-es löket), saját állapot (látta, kilépés) 120 / perc.
    let writes = TrackRateLimiter(perMinute: 30, burst: 10)
    let personal = TrackRateLimiter(perMinute: 120, burst: 30)

    /// További engedett eredetek a WebSockethez (fordított proxy mögött, ha a `Host` eltér a böngészőétől):
    /// `THINKNODES_PUBLIC_ORIGIN`, vesszővel elválasztva, pl. `https://thinknodes.example.org`.
    let allowedOrigins: Set<String>
    /// Az oldalak frissítéscsatornája (Collaboration.pages): a Log oldala ezen tudja meg, ha új szerverváltozat fut
    /// (page-updates.js `data-build`), és újratölt.
    var pages: PageUpdates?

    init(store: WorksheetStore) {
        self.store = store
        allowedOrigins = Set((ProcessInfo.processInfo.environment["THINKNODES_PUBLIC_ORIGIN"] ?? "").split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces).lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "/")) }
            .filter { !$0.isEmpty })
        inbox = TrackInbox(directory: store.dataRoot.appendingPathComponent(".log-inbox", isDirectory: true))
        track.onChange = { [weak self] change in self?.changed(change) }
        store.mentionsChanged = { [weak self] user in self?.mentionsChanged(user) }
        // Lap / mappa átnevezése, áthelyezése: a Log `@/…` hivatkozásai az új útvonalat kapják (döntés: 2026-12-07).
        store.sheetMoved = { [weak self] project, from, to in _ = try? self?.track.renameLinks(project, from: from, to: to) }
    }

    /// A felhasználó említés-gyűjteménye változott: a postafiókot figyelő lapjai megkapják az új számot.
    private func mentionsChanged(_ name: String) {
        let targets = lock.withLock { subscribers.values.filter { $0.inbox && $0.user == name } }
        guard !targets.isEmpty, let user = try? store.user(named: name) else { return }
        for subscriber in targets {
            send(subscriber.socket, MentionNotice(mentions: store.unreadMentionCount(user: user, unlocks: subscriber.unlocks)))
        }
    }

    /// Minden élő kapcsolat bontása (jog- vagy fiókváltozás után): a lapok újracsatlakoznak, és a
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

    /// A projekt jogai változtak (tag meghívása, eltávolítása): a tagok és az adminok postafiókja a projekt mostani
    /// számlálóival frissül, így az újonnan meghívott tag főoldalán a projekt azonnal megjelenik (nem csak a Log következő
    /// változásakor). A kikerült tagé a következő lekéréskor tisztul (inboxEntries).
    func projectAccessChanged(_ project: String) {
        guard let audience = try? store.trackAudience(project) else { return }
        updateInboxes(TrackChange(project: audience.project, rev: 0, personal: nil))
    }

    /// A postafiókok frissítése: saját változásnál csak a felhasználóé, egyébként a projekt tagjaié és az adminoké. Csak a
    /// ténylegesen változott tételek mennek ki, és csak a főoldalt figyelő lapoknak.
    private func updateInboxes(_ change: TrackChange) {
        let users = change.personal.map { [$0] } ?? ((try? store.trackAudience(change.project.key))?.users ?? [])
        var touched: [String: TrackCounts] = [:]
        if !users.isEmpty, let counts = try? track.counts(change.project, users: users) {
            for (user, count) in counts where inbox.update(user, project: change.project.key, counts: count) { touched[user] = count }
        }
        // Nyilvános projekt: a nem tag olvasók közül azoké is, akiknek már van postafiókjuk (a saját jogaikkal számolva);
        // különben csak a saját következő olvasásukkor frissülne.
        if change.personal == nil, let root = try? WorksheetPath([change.project.key]), store.publiclyReadable(root) {
            let members = Set(users)
            for name in inbox.owners() where !members.contains(name) {
                guard let user = try? store.user(named: name), let access = try? store.trackAccess(change.project.key, user: user),
                      access.project.directory == change.project.directory,
                      let count = try? track.counts(access.project, rights: access.rights),
                      inbox.update(name, project: change.project.key, counts: count) else { continue }
                touched[name] = count
            }
        }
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

    /// A projekt Logja: `/<projekt>/?log` (almappa címén is a projekté; docs/url-plan.md).
    func logPage(_ req: Request, project raw: String, identity: SessionInfo) async throws -> Response {
        let store = self.store
        let access = try await req.application.threadPool.runIfActive {
            try store.trackAccess(raw, user: identity.user, unlocks: identity.unlocks)
        }
        let project = access.project.key
        let back = Self.returnAddress(req.query[String.self, at: "from"], project: project)
        let header = siteHeader(path: project, project: project, user: identity.user, csrf: identity.csrf, back: back, labels: store.folderTitles([project]),
                                here: "/" + WorksheetPath.encodeSegment(project) + "/?map", next: "/" + WorksheetPath.encodeSegment(project) + "/?log")
        let address = "/" + WorksheetPath.encodeSegment(project) + "/?log"
        if (req.url.query ?? "").split(separator: "&").contains(where: { $0 == "lista" || $0.hasPrefix("lista=") }) {
            return try await plainLogPage(req, access: access, header: header, address: address)
        }
        return htmlPage(title: "Log · \(project)", body: """
            \(header)
            <main class="shell track-page" id="track" data-project="\(escaped(project))" data-csrf="\(identity.csrf ?? "")" data-back="\(escaped(back))">
              <noscript><p>A Log szerkesztéséhez JavaScript szükséges. <a href="\(escaped(address))&amp;lista">A bejegyzések listája (csak olvasható)</a></p></noscript>
            </main>
            <script type="module" src="/log.js?v=30"></script>
            """, updates: pages?.subscribe(.index))
    }

    /// A Log szkript nélküli, csak olvasható listája (`/<projekt>/?log&lista`): a lomtárban nem lévő bejegyzések, elöl a
    /// rögzítettek, utána a legutóbb módosítottak (a sor ugyanaz, mint az oldaltérképen: `trackRowHTML`). A bejegyzés
    /// részletei, a szűrés és az írás a szkriptes Logban.
    private func plainLogPage(_ req: Request, access: TrackAccess, header: String, address: String) async throws -> Response {
        let store = self.store, track = self.track
        let (rows, total) = try await req.application.threadPool.runIfActive { () throws -> (String, Int) in
            let snapshot = try track.snapshot(access.project, rights: access.rights)
            let unseen = Set(snapshot.unseen)
            let listed = snapshot.tickets.filter { $0.trashed == nil }.sorted { a, b in a.pinned != b.pinned ? a.pinned : a.updated > b.updated }
            let settings = try? store.settings()
            var people: [String: TrackRowContext.Person] = [:]
            for name in Set(listed.flatMap { [$0.author] + [$0.assignee].compactMap { $0 } }) {
                people[name] = .init(name, settings: settings, photos: access.rights.user != nil)
            }
            let writer = access.rights.write && access.rights.user != nil
            let groups = snapshot.groups.map { group in
                writer || (snapshot.me.map(group.members.contains) ?? false) ? group : TrackGroup(name: group.name, members: [])
            }
            let context = TrackRowContext(unseen: unseen, people: people, groups: groups, me: snapshot.me, linkBase: address)
            return (listed.map { trackRowHTML($0, context) }.joined(), listed.count)
        }
        return htmlPage(title: "Log · \(access.project.key)", body: """
            \(header)
            <main class="shell track-page track-plain">
              <h1>Log</h1>
              <p class="muted">Csak olvasható lista (\(total) bejegyzés). A bejegyzés részleteihez és az íráshoz <a href="\(escaped(address))">a Log JavaScripttel</a> nyílik.</p>
              \(total == 0 ? "<p class=\"muted\">Még nincs bejegyzés.</p>" : "<ol class=\"track-list\">\(rows)</ol>")
            </main>
            """)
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

        typealias Person = TrackRowContext.Person
        struct Listing: Encodable, Sendable {
            let snapshot: TrackSnapshot
            let members: [String]
            /// A tagok és a listában szereplő szerzők színe és avatarja (a beállításokból).
            let people: [String: Person]
            /// A küldött ticketek kész sora (ticket-azonosító → HTML; `trackRowHTML`): a Log oldala ezt illeszti be.
            let rows: [String: String]
        }
        app.get("api", "track", ":project") { req async throws -> Response in
            let (access, _) = try await access(req)
            let since = req.query[Int.self, at: "since"]
            return try await run(req) {
                var snapshot = try track.snapshot(access.project, rights: access.rights, since: since)
                let settings = try store.settings()
                // A tagok (és az adminok) neve, valamint a csoportok tagsága csak írási joggal megy ki:
                // nyilvános projekt olvasója, névtelen látogató ne derítse fel a fiókneveket.
                let writer = access.rights.write && access.rights.user != nil
                // A „neked szól” jelhez a kérő csoportjai kellenek (a teljes tagsággal számolva); a sorokba a tagok neve
                // csak annak kerül, aki a tagságot amúgy is megkapja.
                let ownGroups = snapshot.groups.filter { group in snapshot.me.map(group.members.contains) ?? false }
                if !writer { snapshot.groups = snapshot.groups.map { TrackGroup(name: $0.name, members: []) } }
                let rowGroups = writer ? snapshot.groups : snapshot.groups.map { group in ownGroups.first { $0.name == group.name } ?? group }
                var names = writer ? Set(access.members) : []
                for ticket in snapshot.tickets {
                    names.insert(ticket.author)
                    if let name = ticket.lastCommenter { names.insert(name) }
                    if let name = ticket.assignee { names.insert(name) }
                }
                if let me = access.rights.user { names.insert(me) }
                let people = Dictionary(uniqueKeysWithValues: names.map {
                    ($0, Person($0, settings: settings, photos: access.rights.user != nil))
                })
                let context = TrackRowContext(unseen: Set(snapshot.unseen), people: people, groups: rowGroups, me: snapshot.me)
                let rows = Dictionary(uniqueKeysWithValues: snapshot.tickets.map { ($0.id, trackRowHTML($0, context)) })
                return Listing(snapshot: snapshot, members: writer ? access.members : [], people: people, rows: rows)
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
            /// A ticketek kész sora (mint a listában).
            let rows: [String: String]
        }
        app.get("api", "track", ":project", "tag", ":tag") { req async throws -> Response in
            let (access, identity) = try await access(req)
            guard let raw = req.parameters.get("tag"), let tag = TrackText.normalizedTag(raw) else { throw Abort(.badRequest) }
            return try await run(req) {
                let tickets = try track.tagged(access.project, tag: tag, rights: access.rights)
                let snapshot = try track.snapshot(access.project, rights: access.rights, since: nil)
                let settings = try store.settings()
                let names = Set(tickets.flatMap { [$0.author] + [$0.assignee].compactMap { $0 } })
                let people = Dictionary(uniqueKeysWithValues: names.map { ($0, Person($0, settings: settings, photos: access.rights.user != nil)) })
                let own = snapshot.groups.filter { group in snapshot.me.map(group.members.contains) ?? false }
                let writer = access.rights.write && access.rights.user != nil
                let groups = writer ? snapshot.groups : snapshot.groups.map { group in own.first { $0.name == group.name } ?? TrackGroup(name: group.name, members: []) }
                let context = TrackRowContext(unseen: Set(snapshot.unseen), people: people, groups: groups, me: snapshot.me)
                return Tagged(tag: tag, tickets: tickets,
                              boxes: try store.taggedBoxes(access.project.key, tag: tag, user: identity.user, unlocks: identity.unlocks),
                              rows: Dictionary(uniqueKeysWithValues: tickets.map { ($0.id, trackRowHTML($0, context)) }))
            }
        }
        app.on(.POST, "api", "track", ":project", body: .collect(maxSize: "512kb")) { req async throws -> Response in
            let (access, _) = try await access(req)
            try verify(req, token: req.headers.first(name: "X-CSRF-Token"))
            var decoded = try req.content.decode(TrackRequest.self)
            decoded.ai = nil    // az AI-jelzőt csak a szerver (MCP) állíthatja
            let request = decoded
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
            /// Feliratkozás feldolgozása: legfeljebb másodpercenként egy és legfeljebb 50 projekt. A túl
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
                        let mentions = (try? await req.application.threadPool.runIfActive({ store.unreadMentionCount(user: user, unlocks: identity.unlocks) })) ?? 0
                        self.lock.withLock { self.subscribers[key]?.inbox = true }
                        self.send(socket, InboxNotice(inbox: entries, full: true))
                        self.send(socket, MentionNotice(mentions: mentions))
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
        let fallback = "/" + encoded + "/?map"
        // A Log és a Chat Vissza gombja mindig a projekt oldaltérképére visz (akkor is, ha a Fiókom oldalról vagy egy lapról
        // nyílt): a projekt egy mappájának oldaltérképe (a query megmarad: `?map&page=…`) megtartva, minden más cím helyett
        // a projekt gyökerének oldaltérképe.
        guard let from, !from.contains("//"), !from.contains(":"), !from.contains("\\"), !from.contains("#"),
              !from.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) || $0 == " " }) else { return fallback }
        let owned = [project, encoded].contains { name in from.hasPrefix("/" + name + "/") }
        let sitemap = from.split(separator: "?", maxSplits: 1).dropFirst().first.map { query in
            query.split(separator: "&").contains { $0 == "map" || $0.hasPrefix("map=") }
        } ?? false
        return owned && sitemap ? from : fallback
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
