import Crypto
import Foundation
import ThinkRender

/// Az MCP-végpont (`POST /mcp`, docs/mcp-kozponti-vegpont-plan.md) kapcsolója és a személyes tokenek. Külön fájlban él az
/// adatmappában (`.mcp.json`, csak a tulajdonos olvashatja); a tokeneknek csak az SHA-256 lenyomata tárolódik, a teljes érték
/// egyszer, létrehozáskor látszik. A token a felhasználó nevében, annak jogaival dolgozik, az összes projektjében (ahol a projekt
/// AI-kapcsolója be van kapcsolva); a fiók törlésével érvényét veszti (a jelszó cseréje nem vonja vissza – az a Fiók oldalon,
/// tokenenként történik). Egy felhasználónak több tokenje lehet, az admin bármelyiket visszavonhatja.
package final class McpAccess: @unchecked Sendable {
    package struct Token: Codable, Sendable, Equatable {
        package var id: String
        package var user: String
        /// Régi, egy projektre szóló token jele (a `/<projekt>/?mcp` végponté): ilyen már nem készül, a meglévők
        /// betöltéskor törlődnek (döntés 2026-12-10).
        var project: String?
        package var label: String
        var hash: String
        package var created: Date
        package var used: Date?
        /// Régi, csak olvasó token jele: ilyen már nem készül, a meglévők betöltéskor törlődnek (döntés 2026-12-10).
        var readOnly: Bool?
    }

    private struct Stored: Codable {
        /// Az Admin kapcsolója: nil = bekapcsolva (alapból be, döntés 2026-12-10). A régi `enabled` mezőt nem olvassuk.
        var disabled: Bool?
        var tokens: [Token] = []
    }

    static let perUser = 20
    static let labelLimit = 60
    static let prefix = "tn_"

    private let file: URL
    private let lock = NSLock()
    private var stored: Stored

    package init(file: URL) {
        self.file = file
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        stored = (try? Data(contentsOf: file)).flatMap { try? decoder.decode(Stored.self, from: $0) } ?? Stored()
        // A csak olvasó és a projektenkénti (régi) tokenek megszűnnek (döntések 2026-12-10): betöltéskor törlődnek.
        // A fájl a mostani alakban íródik vissza (a régi `enabled` mező is kikerül).
        let raw = (try? Data(contentsOf: file)).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        if stored.tokens.contains(where: { $0.readOnly == true || $0.project != nil }) || raw?["enabled"] != nil {
            stored.tokens.removeAll { $0.readOnly == true || $0.project != nil }
            try? save()
        }
    }

    /// Az Admin kapcsolója; alapból be.
    package var enabled: Bool { lock.withLock { stored.disabled != true } }

    func setEnabled(_ on: Bool) throws {
        try lock.withLock {
            stored.disabled = on ? nil : true
            try save()
        }
    }

    func tokens(of user: String) -> [Token] {
        lock.withLock { stored.tokens.filter { $0.user == user }.sorted { $0.created < $1.created } }
    }

    /// Minden token felhasználónként, a létrehozás sorrendjében (Admin → Felhasználók).
    package var all: [String: [Token]] {
        lock.withLock { Dictionary(grouping: stored.tokens.sorted { $0.created < $1.created }, by: \.user) }
    }

    /// Adminisztrátori visszavonás: a megadott azonosítójú tokenek, bármelyik felhasználóé. Visszaadja, hány törlődött.
    @discardableResult package func revoke(ids: Set<String>) throws -> Int {
        try lock.withLock {
            let before = stored.tokens.count
            stored.tokens.removeAll { ids.contains($0.id) }
            if stored.tokens.count != before { try save() }
            return before - stored.tokens.count
        }
    }

    /// Hány tokenje van felhasználónként (Admin-áttekintés).
    var counts: [String: Int] {
        lock.withLock { stored.tokens.reduce(into: [:]) { $0[$1.user, default: 0] += 1 } }
    }

    /// Új token; a visszaadott titok csak most látható.
    func create(user: String, label rawLabel: String) throws -> (token: Token, secret: String)? {
        let label = String(rawLabel.split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(Self.labelLimit))
        var bytes = [UInt8](repeating: 0, count: 32)
        var generator = SystemRandomNumberGenerator()
        for index in bytes.indices { bytes[index] = generator.next() }
        let secret = Self.prefix + Data(bytes).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
        return try lock.withLock {
            guard stored.tokens.filter({ $0.user == user }).count < Self.perUser else { return nil }
            let token = Token(id: UUID().uuidString.lowercased(), user: user, project: nil, label: label.isEmpty ? "Token" : label,
                              hash: Self.digest(secret), created: Date(), used: nil, readOnly: nil)
            stored.tokens.append(token)
            try save()
            return (token, secret)
        }
    }

    func revoke(id: String, user: String) throws {
        try lock.withLock {
            let before = stored.tokens.count
            stored.tokens.removeAll { $0.id == id && $0.user == user }
            if stored.tokens.count != before { try save() }
        }
    }

    /// A titokhoz tartozó token; az utolsó használat ideje legfeljebb óránként íródik ki.
    func authenticate(_ secret: String, now: Date = Date()) -> Token? {
        guard secret.hasPrefix(Self.prefix), secret.utf8.count <= 128 else { return nil }
        let hash = Self.digest(secret)
        return lock.withLock {
            guard let index = stored.tokens.firstIndex(where: { $0.hash == hash }) else { return nil }
            if stored.tokens[index].used.map({ now.timeIntervalSince($0) > 3600 }) ?? true {
                stored.tokens[index].used = now
                try? save()
            }
            return stored.tokens[index]
        }
    }

    private static func digest(_ secret: String) -> String {
        SHA256.hash(data: Data(secret.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private func save() throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(stored).write(to: file, options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
    }
}

/// Az MCP futás közbeni (nem tárolt) állapota: az egyszer használható feltöltési címek és az, hogy melyik lapról
/// készült nemrég mentett állapot az AI módosítása előtt.
final class McpRuntime: @unchecked Sendable {
    struct Upload: Sendable {
        let user: String
        let project: String
        /// A lap mappája (a projekttel kezdve) és a lap neve.
        let folder: [String]
        let sheet: String
        let filename: String
        /// A doboz alatti megjegyzés (ha az AI adott).
        let comment: String?
        /// `file`: egy fájl a lapra; `files`: ZIP, a fájljai a lap mappájába; `web`: ZIP, weboldal (.web).
        var kind = "file"
        /// ZIP: a tartalom dobozként a lapra is kerül-e.
        var place = true
        /// `web`: a doboz módja (`live` / `passive`) és egy meglévő weboldal hivatkozása, amelyet a ZIP teljesen lecserél.
        var mode: String?
        var replace: String?
        /// `csv` (letöltési jegy): a táblázat tartománya ("A1:D50"); nil: a teljes táblázat.
        var range: String?
        let expires: Date
    }

    static let uploadLifetime: TimeInterval = 600
    static let snapshotInterval: TimeInterval = 1800
    private let lock = NSLock()
    private var uploads: [String: Upload] = [:]
    private var snapshots: [String: Date] = [:]

    /// Új feltöltési cím jegye (256 bit véletlen); a lejártak közben törlődnek.
    func issue(user: String, project: String, folder: [String], sheet: String, filename: String, comment: String? = nil,
               kind: String = "file", place: Bool = true, mode: String? = nil, replace: String? = nil, range: String? = nil) -> String {
        var generator = SystemRandomNumberGenerator()
        let id = (0..<4).map { _ in String(generator.next() as UInt64, radix: 36) }.joined()
        let now = Date()
        lock.withLock {
            uploads = uploads.filter { $0.value.expires > now }
            // Legfeljebb 200 élő jegy (a legrégebbi megy).
            if uploads.count >= 200, let oldest = uploads.min(by: { $0.value.expires < $1.value.expires })?.key { uploads.removeValue(forKey: oldest) }
            uploads[id] = Upload(user: user, project: project, folder: folder, sheet: sheet, filename: filename, comment: comment,
                                 kind: kind, place: place, mode: mode, replace: replace, range: range, expires: now.addingTimeInterval(Self.uploadLifetime))
        }
        return id
    }

    /// A jegy kivétele (egyszer használható); nil, ha nincs vagy lejárt.
    func redeem(_ id: String) -> Upload? {
        lock.withLock {
            guard let upload = uploads.removeValue(forKey: id), upload.expires > Date() else { return nil }
            return upload
        }
    }

    /// Sikertelen feltöltés után a jegy visszakerül (a lejáratáig újra próbálható).
    func restore(_ id: String, _ upload: Upload) {
        lock.withLock { if upload.expires > Date() { uploads[id] = upload } }
    }

    // MARK: Műveletazonosítók (biztonságos újrapróbálás)
    // Az író eszközök `operation_id` mezője: tokenenként és eszközönként a már végrehajtott művelet válasza egy óráig
    // megmarad; ugyanazzal az azonosítóval ismételt hívás nem hajtódik végre újra, a régi választ kapja (ha a válasz
    // a hálózaton elveszett, az ismétlés nem készít másolatot). Nem tárolt: a szerver újraindításakor elvész.
    enum Operation { case new, running, done([String: Any]) }
    static let operationLifetime: TimeInterval = 3600
    private var operations: [String: (result: [String: Any]?, at: Date)] = [:]

    func beginOperation(_ key: String) -> Operation {
        let now = Date()
        return lock.withLock {
            if operations.count > 2_000 { operations = operations.filter { now.timeIntervalSince($0.value.at) < Self.operationLifetime } }
            if let entry = operations[key], now.timeIntervalSince(entry.at) < Self.operationLifetime {
                // Egy percnél régebb óta „futó” művelet beragadt (pl. megszakadt kérés): újra indítható.
                if let result = entry.result { return .done(result) }
                if now.timeIntervalSince(entry.at) < 60 { return .running }
            }
            operations[key] = (nil, now)
            return .new
        }
    }

    /// `result` nil: a művelet nem sikerült, az azonosító újra használható.
    func endOperation(_ key: String, _ result: [String: Any]?) {
        lock.withLock { if let result { operations[key] = (result, Date()) } else { operations[key] = nil } }
    }

    // MARK: Amit az AI a lapból látott
    // Tokenenként és laponként a dobozok és vonalak utoljára látott állapota (`read_sheet`, illetve az AI saját mentése).
    // Ha az AI olyat írna felül, amit azóta más módosított, hibát kap (`McpServer.change`). Nem tárolt, 6 óráig él.
    static let seenLifetime: TimeInterval = 6 * 3600
    private var seen: [String: (nodes: [String: Idea], edges: [String: Connection], at: Date)] = [:]

    func known(_ key: String) -> (nodes: [String: Idea], edges: [String: Connection])? {
        lock.withLock {
            guard let entry = seen[key], Date().timeIntervalSince(entry.at) < Self.seenLifetime else { return nil }
            return (entry.nodes, entry.edges)
        }
    }

    /// A `view_sheet` utolsó képének dobozai (lapra és tokenre): a `highlight: "changed"` ehhez hasonlít.
    private var views: [String: (nodes: [Idea], at: Date)] = [:]

    func viewed(_ key: String) -> [Idea]? { lock.withLock { views[key]?.nodes } }

    func remember(view key: String, _ sheet: Worksheet) {
        let now = Date()
        lock.withLock {
            if views.count >= 200, let oldest = views.min(by: { $0.value.at < $1.value.at })?.key { views.removeValue(forKey: oldest) }
            views[key] = (sheet.nodes, now)
        }
    }

    /// `only`: csak ezek az elemek frissülnek (az AI saját módosításai); nil: a teljes lap (olvasás).
    func remember(_ key: String, _ sheet: Worksheet, only: Set<String>? = nil) {
        let now = Date()
        lock.withLock {
            if seen.count > 500 { seen = seen.filter { now.timeIntervalSince($0.value.at) < Self.seenLifetime } }
            if seen.count > 500, let oldest = seen.min(by: { $0.value.at < $1.value.at })?.key { seen.removeValue(forKey: oldest) }
            var entry = only == nil ? ([:], [:], now) : seen[key] ?? ([:], [:], now)
            guard only == nil || seen[key] != nil else { return }
            for node in sheet.nodes where only?.contains(node.id) ?? true { entry.0[node.id] = node }
            for edge in sheet.edges where only?.contains(edge.id) ?? true { entry.1[edge.id] = edge }
            if let only {
                let nodes = Set(sheet.nodes.map(\.id)), edges = Set(sheet.edges.map(\.id))
                for id in only { if !nodes.contains(id) { entry.0[id] = nil }; if !edges.contains(id) { entry.1[id] = nil } }
            }
            seen[key] = (entry.0, entry.1, now)
        }
    }

    /// Igaz, ha a lapról most kell mentett állapotot készíteni (az utolsó óta eltelt a szünet); a hívás meg is jegyzi.
    func claimSnapshot(_ key: String) -> Bool {
        let now = Date()
        return lock.withLock {
            if let last = snapshots[key], now.timeIntervalSince(last) < Self.snapshotInterval { return false }
            if snapshots.count > 5_000 { snapshots = snapshots.filter { now.timeIntervalSince($0.value) < Self.snapshotInterval } }
            snapshots[key] = now
            return true
        }
    }
}
