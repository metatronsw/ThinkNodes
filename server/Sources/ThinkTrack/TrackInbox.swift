import Foundation

/// Felhasználónkénti postafiók: melyik projektben hány új bejegyzés van, és ebből hány szól neki (csak a nem nulla
/// tételek). A főoldal ebből dolgozik, így nem kell minden projekt naplóját betölteni és átnézni.
///
/// Tárolás: `<mappa>/<felhasználó>.json`; a memóriában is megvan, lemezre halasztva kerül (`flushDelay`, `flush()`).
/// A befogadó rendszer tölti: projektváltozáskor az érintett felhasználók számlálóját írja be (`update`), első
/// használatkor egyszer felépíti (`replace`). Az `onChange` minden tényleges változást jelez – ide köthető majd például
/// a levélküldés (most nincs).
public final class TrackInbox: @unchecked Sendable {
    /// (felhasználó, projekt, új számláló) – csak ha a számláló tényleg változott.
    public var onChange: (@Sendable (String, String, TrackCounts) -> Void)?

    private let directory: URL
    private let flushDelay: TimeInterval
    private let lock = NSLock()
    private var boxes: [String: [String: TrackCounts]] = [:]
    private var missing: Set<String> = []
    private var dirty: Set<String> = []
    private var scheduled = false

    public init(directory: URL, flushDelay: TimeInterval = 2) {
        self.directory = directory.standardizedFileURL
        self.flushDelay = flushDelay
    }

    /// A felhasználó postafiókja; nil, ha még nincs (első használatkor `replace`-szel kell felépíteni).
    public func entries(_ user: String) -> [String: TrackCounts]? {
        lock.withLock { load(user) }
    }

    /// Egy projekt számlálója; nulla = kikerül. Csak meglévő postafiókot módosít (a hiányzót a teljes felépítés hozza
    /// létre, különben a többi projekt kimaradna belőle). Igaz, ha változott.
    @discardableResult
    public func update(_ user: String, project: String, counts: TrackCounts) -> Bool {
        let changed = lock.withLock { () -> Bool in
            guard var box = load(user) else { return false }
            let previous = box[project] ?? TrackCounts()
            guard previous != counts else { return false }
            box[project] = counts.unseen > 0 ? counts : nil
            store(user, box)
            return true
        }
        if changed { onChange?(user, project, counts) }
        return changed
    }

    /// A teljes postafiók (első felépítés).
    public func replace(_ user: String, _ entries: [String: TrackCounts]) {
        lock.withLock { store(user, entries.filter { $0.value.unseen > 0 }) }
    }

    /// Projekt törlése a postafiókból (pl. már nem látja, vagy a projekt megszűnt).
    public func remove(_ user: String, project: String) {
        lock.withLock {
            guard var box = load(user), box[project] != nil else { return }
            box[project] = nil
            store(user, box)
        }
    }

    /// A felhasználók, akiknek van postafiókjuk (a memóriában vagy a lemezen): a nyilvános projekt nem tag olvasóinak
    /// frissítéséhez (TrackRoutes `updateInboxes`).
    public func owners() -> [String] {
        lock.withLock {
            var names = Set(boxes.keys)
            if directoryIsSafe {
                for name in (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? [] where name.hasSuffix(".json") {
                    let user = String(name.dropLast(5))
                    if TrackText.isValidName(user) { names.insert(user) }
                }
            }
            return names.sorted()
        }
    }

    public func flush() {
        let pending = lock.withLock { () -> [(String, [String: TrackCounts])] in
            scheduled = false
            defer { dirty.removeAll() }
            return dirty.compactMap { user in boxes[user].map { (user, $0) } }
        }
        guard !pending.isEmpty, lock.withLock({ directoryIsSafe }) else { return }
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        for (user, box) in pending {
            guard let data = try? encoder.encode(box) else { continue }
            if (try? data.write(to: url(user), options: .atomic)) == nil { lock.withLock { _ = dirty.insert(user) } }
        }
    }

    // MARK: Belső (a zár alatt)

    private func url(_ user: String) -> URL { directory.appendingPathComponent(user + ".json") }

    /// A mappa nem lehet hivatkozás.
    private var directoryIsSafe: Bool {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: directory.path) else { return true }
        return attributes[.type] as? FileAttributeType == .typeDirectory
    }

    private func load(_ user: String) -> [String: TrackCounts]? {
        if let box = boxes[user] { return box }
        guard TrackText.isValidName(user), !missing.contains(user), directoryIsSafe else { return nil }
        let file = url(user)
        let attributes = try? FileManager.default.attributesOfItem(atPath: file.path)
        guard attributes?[.type] as? FileAttributeType == .typeRegular, let data = try? Data(contentsOf: file),
              let box = try? JSONDecoder().decode([String: TrackCounts].self, from: data) else {
            missing.insert(user)
            return nil
        }
        boxes[user] = box
        return box
    }

    private func store(_ user: String, _ box: [String: TrackCounts]) {
        guard TrackText.isValidName(user) else { return }
        boxes[user] = box
        missing.remove(user)
        dirty.insert(user)
        guard !scheduled else { return }
        scheduled = true
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + flushDelay) { [weak self] in self?.flush() }
    }
}
