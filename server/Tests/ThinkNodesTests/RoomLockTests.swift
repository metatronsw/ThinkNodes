import Foundation
import Testing
import VaporTesting
@testable import ThinkNodes
@testable import ThinkCore
@testable import ThinkRender

// Munkalaponkénti (szobánkénti) zár a közös szerkesztésben (Collaboration.withRoom; docs/szinkron-modositasok-plan.md,
// 5. szakasz): egy lap művelete nem akasztja meg a többi lapét, és a párhuzamos műveletek nem akadnak össze.

private final class Flag: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Bool
    init(_ value: Bool) { self.value = value }
    /// Igaz, ha be volt állítva (és kikapcsolja).
    func take() -> Bool { lock.withLock { let was = value; value = false; return was } }
}

private final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [String: Int] = [:]
    func add(_ key: String, _ amount: Int = 1) { lock.withLock { values[key, default: 0] += amount } }
    subscript(_ key: String) -> Int { lock.withLock { values[key] ?? 0 } }
}

/// Egy projekt több lapja, lapunként néhány szerkesztővel (a résztvevő azonosítója: lap + sorszám).
private struct LockRooms {
    let root: URL
    let store: WorksheetStore
    let live: Collaboration
    let user = User(name: "anna", role: .admin, passwordHash: "")
    let loop = MultiThreadedEventLoopGroup.singleton.next()
    var paths: [WorksheetPath] = []

    init(sheets: Int, clients: Int) throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-roomlock-\(UUID())")
        store = try WorksheetStore(root: root)
        store.auditScopedSaves = true
        live = Collaboration(store: store)
        _ = try store.open(try WorksheetPath(["zarak"]), user: user)
        for index in 0..<sheets {
            let path = try WorksheetPath(["zarak", "lap\(index)"])
            var sheet = try store.open(path, user: user)
            sheet.nodes = (0..<12).map { Idea(id: "n\($0)", text: "Doboz \($0)", position: Point(x: Double($0) * 200, y: 0)) }
            _ = try live.update(path, sheet: sheet, user: user, client: nil)
            paths.append(path)
            for client in 0..<clients { try poll(path, client: "lap\(index)-\(client)") }
        }
    }

    @discardableResult
    func poll(_ path: WorksheetPath, client: String, action: String = "poll", node: String? = nil) throws -> LiveState {
        try live.presence(path, user: user, client: client, action: action, node: node, since: nil, loop: loop, editing: true).0
    }

    /// A `client` a mostani laphoz képest elmozdít egy dobozt (különbségként).
    func move(_ path: WorksheetPath, client: String, node: Int, by: Double) throws -> PatchOutcome {
        let base = try store.load(path, user: user)
        var edited = base
        edited.nodes[node].position.x += by
        var patch = WorksheetPatch.between(base, edited)
        patch.id = UUID().uuidString
        patch.base = base.revision
        return try live.patch(path, patch: patch, user: user, client: client)
    }

    func cleanUp() {
        #expect(store.scopedMismatches.withLock { $0 } == 0, "a szűkített mentés eltért a teljestől")
        try? FileManager.default.removeItem(at: root)
    }
}

/// Amíg egy lap szobájának zárja foglalt (lassú művelet), a másik lap műveletei és a projekt közös lekérdezései
/// lefutnak; ugyanannak a lapnak a következő művelete megvárja.
@Test(.timeLimit(.minutes(1))) func roomLocksAreIndependent() throws {
    let rooms = try LockRooms(sheets: 2, clients: 1)
    defer { rooms.cleanUp() }
    let slow = rooms.paths[0], other = rooms.paths[1]
    let armed = Flag(true), entered = DispatchSemaphore(value: 0), release = DispatchSemaphore(value: 0)
    rooms.live.roomHook = { key in
        if key == slow.url, armed.take() { entered.signal(); release.wait() }
    }
    let first = DispatchSemaphore(value: 0), second = DispatchSemaphore(value: 0), elsewhere = DispatchSemaphore(value: 0)
    let live = rooms.live, user = rooms.user, loop = rooms.loop
    // 1. Az első lapon egy művelet a zár alatt megáll.
    Thread.detachNewThread { live.noteActivity(slow, client: "lap0-0"); first.signal() }
    #expect(entered.wait(timeout: .now() + 20) == .success)
    // 2. Ugyanazon a lapon a következő művelet vár.
    Thread.detachNewThread {
        _ = try? live.presence(slow, user: user, client: "lap0-0", action: "poll", node: nil, since: nil, loop: loop, editing: true)
        second.signal()
    }
    #expect(second.wait(timeout: .now() + 0.3) == .timedOut, "ugyanaz a lap: vár a zárra")
    // 3. A másik lapon minden megy: jelenlét, kijelölés, mentés, tevékenység, pótlás; és a projekt közös lekérdezései.
    let results = Counter()
    Thread.detachNewThread {
        if (try? rooms.poll(other, client: "lap1-0")) != nil { results.add("poll") }
        if (try? rooms.poll(other, client: "lap1-0", action: "select", node: "n1")) != nil { results.add("select") }
        if (try? rooms.move(other, client: "lap1-0", node: 1, by: 32))?.saved == true { results.add("save") }
        live.noteActivity(other, client: "lap1-0")
        if (try? live.changes(other, since: 0, user: user)) == nil { results.add("changes") }   // 410: a napló nem ér vissza
        if live.occupied(other.url) && live.occupied(slow.url) { results.add("occupied") }
        if live.projectPeople("zarak").users.first?.places.count == 2 { results.add("people") }
        if live.selections(project: "zarak", sheet: other).first?.box == "n1" { results.add("selections") }
        elsewhere.signal()
    }
    #expect(elsewhere.wait(timeout: .now() + 20) == .success, "a másik lap műveletei nem várnak az első lap zárjára")
    for name in ["poll", "select", "save", "changes", "occupied", "people", "selections"] { #expect(results[name] == 1, "\(name)") }
    #expect(first.wait(timeout: .now()) == .timedOut && second.wait(timeout: .now()) == .timedOut, "az első lap közben végig foglalt")
    // 4. Elengedve az első lap műveletei is végigmennek.
    release.signal()
    #expect(first.wait(timeout: .now() + 20) == .success && second.wait(timeout: .now() + 20) == .success)
}

/// A jelenlévők kivonata követi a szobákat: belépés, kilépés, bezárás, lejárat; az üres szoba megszűnik (újra belépve
/// új szoba nyílik), a szoba nélküli mentés nem hoz létre szobát.
@Test func roomRosterFollowsPresence() throws {
    var rooms = try LockRooms(sheets: 2, clients: 1)
    defer { rooms.cleanUp() }
    let a = rooms.paths[0], b = rooms.paths[1]
    #expect(rooms.live.occupied(a.url) && rooms.live.occupied(b.url))
    #expect(rooms.live.projectPeople("zarak").users.map(\.name) == ["anna"])
    #expect(rooms.live.projectPeople("zarak").users.first?.places.map(\.sheet) == ["lap0", "lap1"])
    // A válasz a saját belépést már tartalmazza.
    let joined = try rooms.poll(a, client: "lap0-9")
    #expect(joined.projectPeople?.first?.places.count == 3)
    // Kilépés: a hely eltűnik; az utolsó távozásával a szoba megszűnik.
    try rooms.poll(a, client: "lap0-9", action: "leave")
    #expect(rooms.live.projectPeople("zarak").users.first?.places.count == 2)
    rooms.live.markGoingAway(a, client: "lap0-0")
    #expect(!rooms.live.occupied(a.url) && rooms.live.occupied(b.url))
    #expect(rooms.live.projectPeople("zarak").users.first?.places.map(\.sheet) == ["lap1"])
    #expect(rooms.live.selections(project: "zarak", sheet: nil).map(\.path.url) == [b.url])
    // Szoba nélküli mentés (pl. MCP): nem nyit szobát.
    var sheet = try rooms.store.load(a, user: rooms.user)
    sheet.nodes[0].text = "Szoba nélkül"
    _ = try rooms.live.update(a, sheet: sheet, user: rooms.user, client: nil)
    #expect(!rooms.live.occupied(a.url))
    // A megszűnt szoba résztvevője újra kapcsolódik: új szoba, a régi azonosítóval nem menthet előtte.
    #expect(throws: (any Error).self) { try rooms.move(a, client: "lap0-0", node: 0, by: 16) }
    try rooms.poll(a, client: "lap0-0")
    #expect(try rooms.move(a, client: "lap0-0", node: 0, by: 16).saved)
    #expect(rooms.live.occupied(a.url))
    // Lejárat (tétlen kapcsolat nélkül): a kivonat ezt is követi.
    rooms.live.disconnectGrace = .zero
    rooms.live.markDisconnected(b, client: "lap1-0")
    _ = rooms.live.selections(project: "zarak", sheet: b)
    #expect(!rooms.live.occupied(b.url))
    #expect(rooms.live.projectPeople("zarak").users.first?.places.map(\.sheet) == ["lap0"])
    // Kijelentkezés: a munkamenet résztvevői minden szobából kiesnek.
    _ = try rooms.live.presence(b, user: rooms.user, client: "lap1-5", action: "poll", node: nil, since: nil, loop: rooms.loop, editing: true, session: "munkamenet")
    #expect(rooms.live.occupied(b.url))
    rooms.live.endSession("munkamenet")
    #expect(!rooms.live.occupied(b.url))
    rooms.paths = []
}

/// Párhuzamos terhelés több lapon: jelenlét, kijelölés, mentés, távozás és visszatérés, a projekt közös lekérdezései
/// és üzenetei egyszerre. Nem akadhat össze (időkorlát), minden lap érvényes marad, és a sorszám annyival nő, ahány
/// mentés sikerült.
@Test(.timeLimit(.minutes(2))) func roomLocksSurviveConcurrentLoad() throws {
    let sheets = 4, clients = 3
    let rooms = try LockRooms(sheets: sheets, clients: clients)
    defer { rooms.cleanUp() }
    let start = try rooms.paths.map { try rooms.store.load($0, user: rooms.user).revision }
    let saved = Counter(), done = Counter()
    DispatchQueue.concurrentPerform(iterations: 4) { worker in
        var seed = UInt64(worker) &* 0x9E37_79B9_7F4A_7C15 &+ 1
        func next(_ bound: Int) -> Int {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Int((seed >> 33) % UInt64(bound))
        }
        for _ in 0..<100 {
            let sheet = next(sheets), path = rooms.paths[sheet], client = "lap\(sheet)-\(next(clients))"
            switch next(12) {
            case 0, 1, 2: _ = try? rooms.poll(path, client: client)
            case 3: _ = try? rooms.poll(path, client: client, action: "select", node: "n\(next(12))")
            case 4, 5, 6:
                if (try? rooms.move(path, client: client, node: next(12), by: 16))?.saved == true { saved.add(path.url) }
            // Teljes írás a mentések közben (a nehéz része a tároló zárján kívül fut).
            case 7: if next(3) == 0 { rooms.store.flushLive() } else { rooms.live.noteActivity(path, client: client) }
            case 8: _ = try? rooms.poll(path, client: client, action: "leave")
            case 9:
                _ = rooms.live.projectPeople("zarak")
                _ = rooms.live.occupied(path.url)
                rooms.live.broadcastChat(project: "zarak", message: "{}")
            case 10: _ = rooms.live.selections(project: "zarak", sheet: next(2) == 0 ? nil : path)
            default:
                rooms.live.visit(project: "zarak", client: "terkep-\(worker)", user: rooms.user, color: "#000000", avatar: 1, leaving: next(2) == 0)
                _ = try? rooms.live.changes(path, since: 0, user: rooms.user)
            }
            done.add("ops")
        }
    }
    #expect(done["ops"] == 4 * 100)
    var total = 0
    for (index, path) in rooms.paths.enumerated() {
        let sheet = try rooms.store.load(path, user: rooms.user)
        #expect(sheet.revision == start[index] + saved[path.url], "\(path.url): a sorszám a sikeres mentések száma szerint nő")
        #expect(sheet.nodes.count == 12 && Set(sheet.nodes.map(\.id)).count == 12)
        try sheet.validate()
        total += saved[path.url]
        // A kivonat a szobával egyezik: pontosan akkor foglalt, ha van résztvevője.
        let present = !rooms.live.selections(project: "zarak", sheet: path).isEmpty
        #expect(rooms.live.occupied(path.url) == present)
    }
    #expect(total > 0)
    // A teljes írás után a lemezen is a mostani lapok vannak.
    rooms.store.flushLive()
    for path in rooms.paths {
        let disk = try Worksheet.decodeFile(Data(contentsOf: rooms.store.worksheetURL(path)))
        let live = try rooms.store.load(path, user: rooms.user)
        #expect(disk.revision == live.revision)
        // Félbehagyott ideiglenes fájl és napló nem marad a lap mellett.
        let folder = try rooms.store.worksheetURL(path).deletingLastPathComponent()
        let hidden = try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { $0.contains(".write-") || $0.hasSuffix(".journal") }
        #expect(hidden.isEmpty, "\(path.url): \(hidden)")
    }
}
