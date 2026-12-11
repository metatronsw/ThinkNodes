import Foundation

/// A napló tárolója. Projektenként a `.log/` mappa:
/// - `tickets/<id>.json`: egy ticket teljes adata (hozzászólások, reakciók, történet); változáskor csak ez íródik újra.
/// - `.trash/<id>.json`: a lomtárba tett ticketek.
/// - `index.json`: ticketenként egy rövid sor; futás közben a memóriában a mérvadó, lemezre halasztva kerül
///   (`flushDelay` csend után és `flush()`-kor). Ha hiányzik vagy régebbi a ticketeknél, betöltéskor újraépül.
/// - `groups.json`: a csoportok; `reads/<felhasználó>.json`: olvasottság és elrejtés (halasztva íródik).
/// Projektenként külön zár, így két projekt naplója nem várakoztatja egymást.
public final class TrackStore: @unchecked Sendable {
    public var onChange: (@Sendable (TrackChange) -> Void)?
    /// Az idő forrása (tesztekhez cserélhető).
    public var now: @Sendable () -> Date = { Date() }

    private let flushDelay: TimeInterval
    private let lock = NSLock()
    private var states: [String: ProjectState] = [:]
    private let files = FileManager.default

    /// Egy ticket fájljának legnagyobb mérete; a tesztek kisebbel futnak (a valódi korlátig tölteni lassú).
    let ticketBytes: Int

    public init(flushDelay: TimeInterval = 2, ticketBytes: Int = TrackLimits.ticketBytes) {
        self.flushDelay = flushDelay
        self.ticketBytes = ticketBytes
    }

    // MARK: - Lekérdezések

    /// A lista: `since` nélkül teljes, egyébként az azóta változott ticketek (ha a kért verzió már nem követhető, teljes).
    public func snapshot(_ project: TrackProject, rights: TrackRights, since: Int? = nil) throws -> TrackSnapshot {
        try readable(rights)
        let state = try state(project)
        return try state.lock.withLock {
            try state.loadIfNeeded()
            let full = since.map { $0 < state.deletionFloor || $0 > state.rev } ?? true
            let tickets = full ? Array(state.summaries.values) : state.summaries.values.filter { $0.rev > since! }
            let removed = full ? [] : state.deletions.filter { $0.rev > since! }.map(\.id)
            var unseen: [String] = [], counts = TrackCounts()
            if let user = rights.user {
                let read = try state.readState(user)
                let mine = state.groupsOf(user)
                for summary in state.summaries.values where state.isUnseen(summary, user: user, read: read) {
                    if summary.trashed == nil { unseen.append(summary.id) }
                }
                counts = state.counts(user, read: read, groups: mine)
            }
            return TrackSnapshot(rev: state.rev, full: full, tickets: tickets.sorted { $0.number > $1.number }, removed: removed,
                                 unseen: unseen.sorted(), counts: counts, groups: state.groups,
                                 me: rights.user, writable: rights.write && rights.user != nil, manager: rights.manager, admin: rights.admin)
        }
    }

    /// Egy ticket teljes adata. A lejárt függő változások a naplóban már véglegesként látszanak (a fájlba a következő
    /// íráskor kerülnek).
    public func ticket(_ project: TrackProject, id: String, rights: TrackRights) throws -> Ticket {
        try readable(rights)
        let state = try state(project)
        let now = now()
        return try state.lock.withLock {
            try state.loadIfNeeded()
            var ticket = try state.readTicket(id)
            TrackHistory.settle(&ticket) { _, last in now.timeIntervalSince(last) > TrackHistory.settleAfter }
            // A függő (még nem végleges) változásokból csak a kérő sajátjai mennek ki.
            let own = ticket.pending?.filter { $0.user == rights.user }
            ticket.pending = own?.isEmpty == false ? own : nil
            return ticket
        }
    }

    /// A számlálók (új / neki szól); bejelentkezés nélkül nulla.
    public func counts(_ project: TrackProject, rights: TrackRights) throws -> TrackCounts {
        try readable(rights)
        guard let user = rights.user else { return TrackCounts() }
        let state = try state(project)
        return try state.lock.withLock {
            try state.loadIfNeeded()
            return state.counts(user, read: try state.readState(user), groups: state.groupsOf(user))
        }
    }

    /// A projekt verziója és a kérő számlálói (értesítéshez: kis, gyakori lekérdezés, a gyorsítótárból).
    public func status(_ project: TrackProject, rights: TrackRights) throws -> TrackStatus {
        try readable(rights)
        let state = try state(project)
        return try state.lock.withLock {
            try state.loadIfNeeded()
            guard let user = rights.user else { return TrackStatus(rev: state.rev, counts: TrackCounts()) }
            return TrackStatus(rev: state.rev, counts: state.counts(user, read: try state.readState(user), groups: state.groupsOf(user)))
        }
    }

    /// Több felhasználó számlálója egy projektben (a postafiók frissítéséhez). Jogot nem ellenőriz: a befogadó rendszer
    /// csak olyan felhasználókat ad meg, akik a projektet láthatják.
    public func counts(_ project: TrackProject, users: [String]) throws -> [String: TrackCounts] {
        let state = try state(project)
        return try state.lock.withLock {
            try state.loadIfNeeded()
            var result: [String: TrackCounts] = [:]
            for user in Set(users) where TrackText.isValidName(user) {
                result[user] = state.counts(user, read: try state.readState(user), groups: state.groupsOf(user))
            }
            return result
        }
    }

    /// Szöveges keresés a címben, a szövegben és a hozzászólásokban (kis- és nagybetű, ékezet nem számít; minden szó
    /// kell). `#12` a sorszámra is talál. A találatok azonosítói, a legújabb elöl.
    public func search(_ project: TrackProject, query: String, rights: TrackRights, includeTrash: Bool = false) throws -> [String] {
        try readable(rights)
        let terms = TrackStore.fold(query).split(whereSeparator: \.isWhitespace).map(String.init).prefix(16)
        guard !terms.isEmpty else { return [] }
        let state = try state(project)
        return try state.lock.withLock {
            try state.loadIfNeeded()
            let texts = try state.searchTexts()
            return state.summaries.values.filter { summary in
                guard includeTrash || summary.trashed == nil, let text = texts[summary.id] else { return false }
                return terms.allSatisfy { term in
                    text.contains(term) || (term.hasPrefix("#") && Int(term.dropFirst()) == summary.number)
                }
            }.sorted { $0.number > $1.number }.map(\.id)
        }
    }

    /// A címkével jelölt ticketek (lomtár nélkül).
    public func tagged(_ project: TrackProject, tag: String, rights: TrackRights) throws -> [TicketSummary] {
        try readable(rights)
        guard let tag = TrackText.normalizedTag(tag) else { throw TrackError.invalid("Érvénytelen címke.") }
        let state = try state(project)
        return try state.lock.withLock {
            try state.loadIfNeeded()
            return state.summaries.values.filter { $0.trashed == nil && $0.tags.contains(tag) }.sorted { $0.number > $1.number }
        }
    }

    // MARK: - Műveletek

    /// `members`: a projekt megszólítható felhasználói (címzettnek, felelősnek, csoporttagnak választhatók).
    public func perform(_ project: TrackProject, _ request: TrackRequest, rights: TrackRights, members: [String]) throws -> TrackResult {
        try readable(rights)
        guard let user = rights.user else { throw TrackError.unauthorized }
        let state = try state(project)
        let (result, change) = try state.lock.withLock { () -> (TrackResult, TrackChange?) in
            try state.loadIfNeeded()
            let operation = Operation(store: self, state: state, request: request, rights: rights, user: user,
                                      members: Set(members), now: now())
            let (ticket, personal, changed) = try operation.run()
            if changed || personal { scheduleFlush(state) }
            let counts = state.counts(user, read: try state.readState(user), groups: state.groupsOf(user))
            let change = changed ? TrackChange(project: project, rev: state.rev, personal: nil)
                : personal ? TrackChange(project: project, rev: state.rev, personal: user) : nil
            return (TrackResult(rev: state.rev, ticket: ticket, counts: counts), change)
        }
        if let change { onChange?(change) }
        return result
    }

    /// Lap vagy mappa átnevezése / áthelyezése után (döntés: 2026-12-07) a projekt ticketjeinek szövegében és
    /// hozzászólásaiban a rá mutató `@/…` hivatkozások az új útvonalat kapják (`TrackText.renamingLink`; a lomtárban lévő
    /// ticketekben is). A ticket változásnaplója és ideje nem változik (nem a ticket módosítása). Jogot nem kér: a tároló
    /// hívja a sikeres átnevezés után. Igaz, ha valami átíródott.
    @discardableResult
    public func renameLinks(_ project: TrackProject, from: String, to: String) throws -> Bool {
        guard !from.isEmpty, from != to else { return false }
        let base = project.directory.appendingPathComponent(".log", isDirectory: true)
        guard FileManager.default.fileExists(atPath: base.path) else { return false }
        let state = try state(project)
        let change = try state.lock.withLock { () -> TrackChange? in
            try state.loadIfNeeded()
            var changed = false
            for id in Array(state.summaries.keys) {
                var ticket = try state.readTicket(id)
                let before = ticket
                ticket.text = TrackText.renamingLink(ticket.text, from: from, to: to)
                for index in ticket.comments.indices {
                    ticket.comments[index].text = TrackText.renamingLink(ticket.comments[index].text, from: from, to: to)
                }
                guard ticket != before else { continue }
                // Egy közös revízió: a nyitott naplók a változott ticketeket kapják meg (olvasatlanná nem teszi őket).
                if !changed { state.rev += 1; changed = true }
                ticket.rev = state.rev
                try state.writeTicket(ticket)
            }
            guard changed else { return nil }
            scheduleFlush(state)
            return TrackChange(project: project, rev: state.rev, personal: nil)
        }
        if let change { onChange?(change) }
        return change != nil
    }

    /// Minden függő írás lemezre (leállításkor, tesztekben).
    public func flush() {
        let all = lock.withLock { Array(states.values) }
        for state in all { state.lock.withLock { state.flushNow() } }
    }

    /// A projekt állapota kikerül a memóriából (pl. a mappa törlése után); a függő írások előtte lemezre kerülnek.
    public func forget(_ project: TrackProject) {
        let state = lock.withLock { states.removeValue(forKey: project.directory.path) }
        state?.lock.withLock { state?.flushNow() }
    }

    // MARK: - Belső

    private func readable(_ rights: TrackRights) throws {
        guard rights.read else { throw rights.user == nil ? TrackError.unauthorized : TrackError.forbidden("Ehhez a projekthez nincs hozzáférésed.") }
    }

    /// A projekt állapota. Ha a `.log` mappa közben kicserélődött (törölték, átnevezett projekt helyén új), újratöltődik.
    func state(_ project: TrackProject) throws -> ProjectState {
        let base = project.directory.appendingPathComponent(".log", isDirectory: true)
        let identity = try ProjectState.identity(of: base)
        return lock.withLock {
            if let existing = states[project.directory.path], existing.lock.withLock({ existing.identity == identity }) {
                return existing
            }
            let state = ProjectState(project: project, base: base, identity: identity)
            states[project.directory.path] = state
            return state
        }
    }

    private func scheduleFlush(_ state: ProjectState) {
        guard !state.flushScheduled else { return }
        state.flushScheduled = true
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + flushDelay) { [weak state] in
            guard let state else { return }
            state.lock.withLock { state.flushNow() }
        }
    }

    static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
    }
}

// MARK: - Egy projekt állapota

struct Deletion: Codable, Sendable {
    var id: String
    var rev: Int
}

private struct IndexFile: Codable {
    var format = 1
    var rev: Int
    var nextNumber: Int
    var saved: Date
    var deletionFloor: Int
    var deletions: [Deletion]
    var tickets: [TicketSummary]
    /// A kivonat szabályának változata (TrackLimits.excerptRule); régebbinél a kivonatok betöltéskor újraépülnek.
    var excerpts: Int? = nil
}

final class ProjectState: @unchecked Sendable {
    let project: TrackProject
    let base: URL
    var identity: UInt64?
    let lock = NSLock()

    var loaded = false
    var rev = 0
    var nextNumber = 1
    var summaries: [String: TicketSummary] = [:]
    var deletions: [Deletion] = []
    /// Ennél régebbi verzió óta kért változáslistához már nincs meg minden törlés: teljes lista kell.
    var deletionFloor = 0
    var groups: [TrackGroup] = []
    /// Az ismert nevek (tagok, csoportok) a legutóbbi műveletből: az említés csak ezekre számít; nil = még nincs adat.
    var known: Set<String>?
    private var reads: [String: TrackReadState] = [:]
    private var cachedCounts: [String: TrackCounts] = [:]
    private var texts: [String: String]?
    var indexDirty = false
    var dirtyReads: Set<String> = []
    var flushScheduled = false

    private let files = FileManager.default

    init(project: TrackProject, base: URL, identity: UInt64?) {
        self.project = project
        self.base = base
        self.identity = identity
    }

    var ticketsURL: URL { base.appendingPathComponent("tickets", isDirectory: true) }
    var trashURL: URL { base.appendingPathComponent(".trash", isDirectory: true) }
    var indexURL: URL { base.appendingPathComponent("index.json") }
    var groupsURL: URL { base.appendingPathComponent("groups.json") }
    var readsURL: URL { base.appendingPathComponent("reads", isDirectory: true) }

    static func identity(of url: URL) throws -> UInt64? {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path) else { return nil }
        if attributes[.type] as? FileAttributeType == .typeSymbolicLink { throw TrackError.forbidden("A napló mappája nem lehet hivatkozás.") }
        guard attributes[.type] as? FileAttributeType == .typeDirectory else { throw TrackError.forbidden("A napló helyén fájl van.") }
        return (attributes[.systemFileNumber] as? NSNumber)?.uint64Value
    }

    static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return encoder
    }()
    static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

    static func validID(_ id: String) -> Bool {
        !id.isEmpty && id.utf8.count <= 64 && id.utf8.allSatisfy { (97...122).contains($0) || (48...57).contains($0) || $0 == 45 }
    }

    // MARK: Betöltés

    /// A `.log` almappái sem lehetnek hivatkozások: az írás különben a mappán kívülre vezetne.
    func checkDirectory(_ url: URL) throws {
        guard let attributes = try? files.attributesOfItem(atPath: url.path) else { return }
        guard attributes[.type] as? FileAttributeType == .typeDirectory else { throw TrackError.forbidden("A napló egyik mappája nem mappa.") }
    }

    func loadIfNeeded() throws {
        guard !loaded else { return }
        for directory in [ticketsURL, trashURL, readsURL] { try checkDirectory(directory) }
        var index: IndexFile?
        if let data = try? Data(contentsOf: indexURL) { index = try? Self.decoder.decode(IndexFile.self, from: data) }
        if let index {
            rev = index.rev
            nextNumber = index.nextNumber
            deletions = index.deletions
            deletionFloor = index.deletionFloor
            for var summary in index.tickets where Self.validID(summary.id) {
                if summary.title.count > TrackLimits.title { summary.title = String(summary.title.prefix(TrackLimits.title)) }
                summaries[summary.id] = summary
            }
        }
        // Egyeztetés a fájlokkal: ami újabb az indexnél vagy hiányzik belőle, beolvasódik; ami eltűnt, kikerül.
        let saved = index?.saved ?? .distantPast
        // A kivonat szabálya változott (pl. markdown-jelek nélküli sima szöveg): minden bejegyzés egyszer újra összegződik.
        let currentExcerpts = index?.excerpts == TrackLimits.excerptRule
        var present = Set<String>()
        for (directory, trashed) in [(ticketsURL, false), (trashURL, true)] {
            for (id, modified) in try ticketFiles(in: directory) {
                present.insert(id)
                if currentExcerpts, let known = summaries[id], modified < saved.addingTimeInterval(-1), (known.trashed != nil) == trashed { continue }
                guard let ticket = try? readTicketFile(directory.appendingPathComponent(id + ".json")), ticket.id == id else { continue }
                summaries[id] = Self.summarize(ticket)
                indexDirty = true
            }
        }
        for id in summaries.keys where !present.contains(id) {
            summaries.removeValue(forKey: id)
            deletions.append(Deletion(id: id, rev: rev + 1))
            indexDirty = true
        }
        if indexDirty { rev += 1 }
        for summary in summaries.values {
            rev = max(rev, summary.rev)
            nextNumber = max(nextNumber, summary.number + 1)
        }
        if let data = try? Data(contentsOf: groupsURL), let stored = try? Self.decoder.decode([TrackGroup].self, from: data) {
            groups = stored.filter { TrackText.isValidName($0.name) }
        }
        loaded = true
    }

    private func ticketFiles(in directory: URL) throws -> [(String, Date)] {
        guard files.fileExists(atPath: directory.path) else { return [] }
        let keys: [URLResourceKey] = [.contentModificationDateKey, .isSymbolicLinkKey, .isRegularFileKey]
        return try files.contentsOfDirectory(at: directory, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles]).compactMap { url in
            guard url.pathExtension == "json", let values = try? url.resourceValues(forKeys: Set(keys)),
                  values.isSymbolicLink != true, values.isRegularFile == true else { return nil }
            let id = url.deletingPathExtension().lastPathComponent
            guard Self.validID(id) else { return nil }
            return (id, values.contentModificationDate ?? .distantPast)
        }
    }

    /// A korlátnál hosszabb régi cím betöltéskor levágódik (a következő íráskor így kerül a fájlba).
    private func readTicketFile(_ url: URL) throws -> Ticket {
        var ticket = try Self.decoder.decode(Ticket.self, from: Data(contentsOf: url))
        if ticket.title.count > TrackLimits.title { ticket.title = String(ticket.title.prefix(TrackLimits.title)) }
        return ticket
    }

    func ticketURL(_ id: String, trashed: Bool) -> URL {
        (trashed ? trashURL : ticketsURL).appendingPathComponent(id + ".json")
    }

    func readTicket(_ id: String) throws -> Ticket {
        guard Self.validID(id), let summary = summaries[id] else { throw TrackError.notFound }
        do { return try readTicketFile(ticketURL(id, trashed: summary.trashed != nil)) }
        catch { throw TrackError.notFound }
    }

    // MARK: Írás

    private func ensureDirectory(_ url: URL) throws {
        if !files.fileExists(atPath: base.path) {
            // A projekt mappáját nem hozza létre: ha közben eltűnt, az írás hibát ad.
            guard files.fileExists(atPath: project.directory.path) else { throw TrackError.notFound }
            try files.createDirectory(at: base, withIntermediateDirectories: false)
            identity = try Self.identity(of: base)
        }
        if url != base {
            try checkDirectory(url)
            if !files.fileExists(atPath: url.path) { try files.createDirectory(at: url, withIntermediateDirectories: false) }
        }
    }

    func writeTicket(_ ticket: Ticket) throws {
        let trashed = ticket.trashed != nil
        let directory = trashed ? trashURL : ticketsURL
        try ensureDirectory(directory)
        try Self.encoder.encode(ticket).write(to: directory.appendingPathComponent(ticket.id + ".json"), options: .atomic)
        let other = ticketURL(ticket.id, trashed: !trashed)
        if files.fileExists(atPath: other.path) { try files.removeItem(at: other) }
        let previous = summaries[ticket.id]
        let summary = Self.summarize(ticket, known: known)
        summaries[ticket.id] = summary
        texts?[ticket.id] = Self.searchText(ticket)
        updateCounts(before: previous, after: summary)
        indexDirty = true
    }

    func removeTicket(_ id: String) throws {
        guard let previous = summaries[id] else { throw TrackError.notFound }
        let url = ticketURL(id, trashed: previous.trashed != nil)
        if files.fileExists(atPath: url.path) { try files.removeItem(at: url) }
        summaries.removeValue(forKey: id)
        texts?.removeValue(forKey: id)
        updateCounts(before: previous, after: nil)
        deletions.append(Deletion(id: id, rev: rev))
        if deletions.count > TrackLimits.deletions {
            let dropped = deletions.prefix(deletions.count - TrackLimits.deletions)
            deletionFloor = dropped.last?.rev ?? deletionFloor
            deletions.removeFirst(dropped.count)
        }
        for user in reads.keys {
            if reads[user]!.seen.removeValue(forKey: id) != nil || reads[user]!.unread.remove(id) != nil { dirtyReads.insert(user) }
        }
        indexDirty = true
    }

    func writeGroups() throws {
        try ensureDirectory(base)
        try Self.encoder.encode(groups).write(to: groupsURL, options: .atomic)
        cachedCounts.removeAll()
    }

    /// A függő index- és olvasottság-írások. Ha a mappa közben eltűnt, az írás elmarad (újra betöltéskor egyeztetődik).
    func flushNow() {
        flushScheduled = false
        guard loaded, files.fileExists(atPath: project.directory.path) else { return }
        if indexDirty {
            let index = IndexFile(rev: rev, nextNumber: nextNumber, saved: Date(), deletionFloor: deletionFloor, deletions: deletions,
                                  tickets: summaries.values.sorted { $0.number < $1.number }, excerpts: TrackLimits.excerptRule)
            if (try? ensureDirectory(base)) != nil, let data = try? Self.encoder.encode(index),
               (try? data.write(to: indexURL, options: .atomic)) != nil { indexDirty = false }
        }
        for user in dirtyReads {
            guard let state = reads[user], (try? ensureDirectory(readsURL)) != nil, let data = try? Self.encoder.encode(state),
                  (try? data.write(to: readsURL.appendingPathComponent(user + ".json"), options: .atomic)) != nil else { continue }
            dirtyReads.remove(user)
        }
    }

    // MARK: Olvasottság és számlálók

    func readState(_ user: String) throws -> TrackReadState {
        if let state = reads[user] { return state }
        guard TrackText.isValidName(user) else { throw TrackError.invalid("Érvénytelen felhasználónév.") }
        var state = TrackReadState()
        if let data = try? Data(contentsOf: readsURL.appendingPathComponent(user + ".json")),
           let stored = try? Self.decoder.decode(TrackReadState.self, from: data) { state = stored }
        reads[user] = state
        return state
    }

    func changeRead(_ user: String, _ change: (inout TrackReadState) -> Void) throws {
        var state = try readState(user)
        let before = state
        change(&state)
        guard state != before else { return }
        reads[user] = state
        dirtyReads.insert(user)
        cachedCounts.removeValue(forKey: user)
    }

    func groupsOf(_ user: String) -> Set<String> {
        Set(groups.filter { $0.members.contains(user) }.map(\.name))
    }

    func isUnseen(_ summary: TicketSummary, user: String, read: TrackReadState) -> Bool {
        if read.unread.contains(summary.id) { return true }
        return summary.lastActor != user && max(read.watermark, read.seen[summary.id] ?? 0) < summary.activity
    }

    func isDirect(_ summary: TicketSummary, user: String, groups mine: Set<String>) -> Bool {
        let names = Set(summary.recipients + summary.mentions + [summary.assignee].compactMap { $0 })
        return names.contains(user) || !names.isDisjoint(with: mine)
    }

    private func contribution(_ summary: TicketSummary?, user: String, read: TrackReadState, groups mine: Set<String>) -> TrackCounts {
        guard let summary, summary.trashed == nil,
              isUnseen(summary, user: user, read: read) else { return TrackCounts() }
        return TrackCounts(unseen: 1, direct: isDirect(summary, user: user, groups: mine) ? 1 : 0)
    }

    func counts(_ user: String, read: TrackReadState, groups mine: Set<String>) -> TrackCounts {
        if let cached = cachedCounts[user] { return cached }
        var total = TrackCounts()
        for summary in summaries.values {
            let part = contribution(summary, user: user, read: read, groups: mine)
            total.unseen += part.unseen
            total.direct += part.direct
        }
        cachedCounts[user] = total
        return total
    }

    /// Egy ticket változása a gyorsítótárban lévő számlálókon: csak a különbség (nem számol újra mindent).
    private func updateCounts(before: TicketSummary?, after: TicketSummary?) {
        for (user, var total) in cachedCounts {
            guard let read = reads[user] else { cachedCounts.removeValue(forKey: user); continue }
            let mine = groupsOf(user)
            let old = contribution(before, user: user, read: read, groups: mine)
            let new = contribution(after, user: user, read: read, groups: mine)
            total.unseen += new.unseen - old.unseen
            total.direct += new.direct - old.direct
            cachedCounts[user] = total
        }
    }

    // MARK: Keresés

    func searchTexts() throws -> [String: String] {
        if let texts { return texts }
        var built: [String: String] = [:]
        for summary in summaries.values {
            if let ticket = try? readTicket(summary.id) { built[summary.id] = Self.searchText(ticket) }
        }
        texts = built
        return built
    }

    static func searchText(_ ticket: Ticket) -> String {
        TrackStore.fold(([ticket.title, ticket.text, ticket.author] + ticket.comments.map(\.text)).joined(separator: "\n"))
    }

    // MARK: Összegzés

    static func summarize(_ ticket: Ticket, known: Set<String>? = nil) -> TicketSummary {
        let head = TrackText.parse(ticket.title + "\n" + ticket.text, known: known)
        var mentions = head.mentions, links = head.links
        for comment in ticket.comments {
            let parsed = TrackText.parse(comment.text, known: known)
            for name in parsed.mentions where !mentions.contains(name) && mentions.count < 200 { mentions.append(name) }
            for link in parsed.links where !links.contains(link) && links.count < 200 { links.append(link) }
        }
        // A kivonat a markdown-jelek nélküli sima szöveg (TrackText.plainText), mentéskor egyszer számolva.
        let collapsed = TrackText.plainText(ticket.text)
        let reactions = ticket.reactions?.mapValues(\.count).filter { $0.value > 0 }
        return TicketSummary(id: ticket.id, number: ticket.number, kind: ticket.kind, title: ticket.title,
                             excerpt: String(collapsed.prefix(TrackLimits.excerpt)), author: ticket.author, created: ticket.created,
                             updated: ticket.updated, rev: ticket.rev, activity: ticket.activity, lastActor: ticket.lastActor,
                             status: ticket.status, important: ticket.important, pinned: ticket.pinned, due: ticket.due,
                             assignee: ticket.assignee, recipients: ticket.recipients, mentions: mentions, tags: head.tags,
                             links: links, comments: ticket.comments.count, lastCommenter: ticket.comments.last?.author,
                             reactions: reactions?.isEmpty == false ? reactions : nil, trashed: ticket.trashed,
                             reopened: (ticket.history + (ticket.pending ?? [])).contains { $0.field == "status" && $0.to == TicketStatus.open.rawValue && $0.from != TicketStatus.progress.rawValue } ? true : nil,
                             ai: ticket.ai)
    }
}
