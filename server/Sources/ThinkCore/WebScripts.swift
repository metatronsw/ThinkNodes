import Foundation
import Crypto
import Vapor
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

/// .web oldalak adminisztrátori jóváhagyása: JavaScript és külső elérés (egy beállítás, 2026-12-12).
///
/// - Jóváhagyásra vár minden .web oldal, amelyben szkript van, vagy amely külső címről tölt be erőforrást (CDN-szkript,
///   pl. Tailwind; külső stíluslap, betű, kép, `@import`, `url(https://…)`). A jóváhagyott oldal a saját szkriptjein túl
///   külső (`https:`) szkriptet, stíluslapot, betűt, képet, médiát, keretet is betölthet, és külső címre kérést küldhet
///   (`WebAsset.response`, `external`). Nem jóváhagyott oldalon minden külső forrás tilos.
///
/// - A jóváhagyás kulcsa a .web mappa **tartalmi ujjlenyomata**: a rejtett fájlokon kívül minden közönséges fájl
///   relatív útvonala és SHA-256-ja. Ha bármelyik fájl változik (új, törölt, módosított), az oldal újra jóváhagyásra vár.
///   Átnevezés és áthelyezés nem változtat rajta (az útvonalak a .web mappán belüliek).
/// - **Projektszintű engedély** (2026-12-15, `DocumentPolicy.webScripts`): az adminisztrátor egy projekt minden .web
///   oldalának egyszerre adhat engedélyt – a mostaniaknak, a későbbieknek és a módosítottaknak is, oldalankénti
///   jóváhagyás nélkül. Visszavonva újra az oldalankénti jóváhagyások számítanak.
/// - A jóváhagyások az adatkönyvtár gyökerében vannak (`.web-approvals.json`), ahová a projektek szerkesztői nem írhatnak.
/// - Jóváhagyott oldalon a saját .web mappájából futhat szkript; minden más .web oldalon csak a szerkesztő hídja
///   (`WebAsset.response`, `scripts` paraméter).
/// - A felismerés (`scripts`) csak a jelzéshez kell (doboz ikonja, adminisztrátori teendő); a tiltást a CSP adja,
///   felismeréstől függetlenül minden nem jóváhagyott oldalon.
package final class WebScripts: @unchecked Sendable {
    package enum State: String, Codable, Sendable { case approved, pending }

    package struct Status: Sendable, Equatable {
        package let fingerprint: String
        /// Jóváhagyást igénylő fájlok – szkript vagy külső hivatkozás – (a .web mappán belüli útvonal), legfeljebb
        /// `listLimit` darab.
        package let scripts: [String]
        /// Az összes jóváhagyást igénylő fájl száma.
        package let scriptCount: Int
        package let approved: Bool
        /// Van-e a jelölőnyelvű / CSS fájlokban külső címről betöltött erőforrás (a szerveres kép ezt nem éri el).
        package var external: Bool = false
        package var scripted: Bool { scriptCount > 0 }
        /// A doboz jelzése: nincs szkript → nil.
        package var state: State? { scripted ? (approved ? .approved : .pending) : nil }
    }

    package struct Approval: Codable, Sendable, Equatable {
        package var fingerprint: String
        /// Az adatkönyvtárhoz képesti útvonal a jóváhagyáskor (`projekt/mappa/név.web`), tájékoztató.
        package var path: String
        package var by: String
        package var date: Double
    }

    /// Jóváhagyásra váró, szkriptes .web mappa (az adminisztrátori teendőkhöz).
    package struct Pending: Codable, Sendable, Equatable {
        package var path: String
        package var fingerprint: String
        package var scripts: [String]
        package var scriptCount: Int
        package var date: Double
        /// Külső hivatkozás is van benne (nil: nincs; régi bejegyzésben sincs).
        package var external: Bool?
    }

    private struct Saved: Codable {
        var approved: [Approval] = []
        var pending: [Pending] = []
    }

    static let listLimit = 20
    /// Ennyi ideig érvényes egy mappa bejárásának eredménye (a lapok olvasása gyakori; a fájlok hash-e külön, a
    /// méret / módosítási idő / inode szerint gyorsítótárazott).
    static let freshness: TimeInterval = 2
    static let fileLimit = 50_000
    /// Ennél nagyobb HTML / SVG fájlt nem vizsgál: szkriptesnek számít.
    static let scanLimit = 16 << 20
    static let scriptExtensions: Set<String> = ["js", "mjs", "cjs", "wasm"]
    static let markupExtensions: Set<String> = ["html", "htm", "xhtml", "shtml", "svg", "xml", "xsl", "xslt"]
    /// Ezekben csak külső hivatkozást keres (szkriptet nem).
    static let styleExtensions: Set<String> = ["css"]

    package let file: URL
    private let root: URL
    private let lock = NSLock()
    private var saved: Saved
    private var approvedSet: Set<String>
    private var projectCache: [String: (key: FileKey, allowed: Bool)] = [:]
    private struct FileKey: Equatable { let size: Int64; let modified: Int64; let inode: UInt64 }
    private var fileCache: [String: (key: FileKey, hash: String, scripted: Bool, external: Bool)] = [:]
    private var folderCache: [String: (checked: Date, fingerprint: String, scripts: [String], count: Int, external: Bool)] = [:]
    /// Az első indításkor (a jóváhagyások fájlja még nincs) a meglévő szkriptes .web mappák egyszer jóváhagyódnak.
    package private(set) var needsMigration: Bool

    package init(root: URL) {
        self.root = root
        file = root.appendingPathComponent(".web-approvals.json")
        if let data = try? Data(contentsOf: file), let decoded = try? JSONDecoder().decode(Saved.self, from: data) {
            saved = decoded
            needsMigration = false
        } else {
            saved = Saved()
            needsMigration = !FileManager.default.fileExists(atPath: file.path)
        }
        approvedSet = Set(saved.approved.map(\.fingerprint))
    }

    /// A .web mappa állapota. `path`: az adatkönyvtárhoz képesti útvonal (`projekt/mappa/név.web`); `maxAge`: ennél
    /// régebbi bejárást megismétel (0: mindig friss).
    package func status(of directory: URL, path: String, maxAge: TimeInterval = freshness) -> Status {
        lock.withLock { statusLocked(directory, path: path, maxAge: maxAge) }
    }

    /// Jóváhagyás. `expected`: az adminisztrátor által látott ujjlenyomat; ha közben változott a tartalom, hiba.
    @discardableResult
    package func approve(_ directory: URL, path: String, by user: String, expected: String? = nil, now: Date = Date()) throws -> Status {
        try lock.withLock {
            let current = statusLocked(directory, path: path, maxAge: 0)
            if let expected, expected != current.fingerprint {
                throw WebScriptsError.changed
            }
            saved.approved.removeAll { $0.path == path || $0.fingerprint == current.fingerprint }
            saved.approved.append(Approval(fingerprint: current.fingerprint, path: path, by: user, date: now.timeIntervalSince1970))
            approvedSet = Set(saved.approved.map(\.fingerprint))
            saved.pending.removeAll { $0.path == path }
            try persist()
            return Status(fingerprint: current.fingerprint, scripts: current.scripts, scriptCount: current.scriptCount, approved: true,
                          external: current.external)
        }
    }

    /// Az ujjlenyomat jóváhagyója (nil: nincs jóváhagyva).
    package func approver(of fingerprint: String) -> String? {
        lock.withLock { saved.approved.last { $0.fingerprint == fingerprint }?.by }
    }

    /// A jóváhagyásra váró mappák; a közben eltűnt (átnevezett, törölt) mappák kikerülnek.
    package func pending() -> [Pending] {
        lock.withLock {
            let files = FileManager.default
            let before = saved.pending.count
            saved.pending.removeAll { entry in
                var isDirectory: ObjCBool = false
                return !files.fileExists(atPath: root.appendingPathComponent(entry.path).path, isDirectory: &isDirectory) || !isDirectory.boolValue
            }
            if saved.pending.count != before { try? persist() }
            return saved.pending.filter { !projectAllowedLocked($0.path) }
        }
    }

    /// A projekt minden .web oldala engedélyezett-e (`path`: a projekt neve, vagy egy azon belüli útvonal).
    package func projectAllowed(_ path: String) -> Bool { lock.withLock { projectAllowedLocked(path) } }

    /// A projekt engedélye megváltozott: a .web mappái újra bejárva, a váró lista ehhez igazodik.
    package func rescan(project: String) {
        lock.withLock {
            for (directory, path) in Self.webFolders(in: root.appendingPathComponent(project, isDirectory: true), prefix: [project]) {
                _ = statusLocked(directory, path: path, maxAge: 0)
            }
        }
    }

    /// A projekt beállításfájljából (`.settings.json`), a fájl mérete / ideje / inode-ja szerint gyorsítótárazva. Nem a
    /// `WorksheetStore` zárján át: az állapotot záron belül és kívül is kérik.
    private func projectAllowedLocked(_ path: String) -> Bool {
        guard let project = path.split(separator: "/").first.map(String.init), !project.hasPrefix("."), !project.contains("\\") else { return false }
        let url = root.appendingPathComponent(project, isDirectory: true).appendingPathComponent(".settings.json", isDirectory: false)
        var info = stat()
        guard lstat(url.path, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG else { projectCache[project] = nil; return false }
        let key = Self.key(info)
        if let hit = projectCache[project], hit.key == key { return hit.allowed }
        struct Rule: Decodable { var webScripts: Bool? }
        let allowed = (try? JSONDecoder().decode(Rule.self, from: Data(contentsOf: url)))?.webScripts == true
        projectCache[project] = (key, allowed)
        return allowed
    }

    /// Egyszeri átállás: az adatkönyvtár minden szkriptes .web mappája jóváhagyott lesz (a funkció előtt feltöltött
    /// oldalak tovább működnek). A fájl ezután létezik, így többé nem fut.
    package func migrate(by user: String = "átállás", now: Date = Date()) {
        lock.withLock {
            guard needsMigration else { return }
            for (directory, path) in Self.webFolders(in: root, prefix: []) {
                let current = statusLocked(directory, path: path, maxAge: 0)
                guard current.scripted, !approvedSet.contains(current.fingerprint) else { continue }
                saved.approved.append(Approval(fingerprint: current.fingerprint, path: path, by: user, date: now.timeIntervalSince1970))
                approvedSet.insert(current.fingerprint)
                saved.pending.removeAll { $0.path == path }
            }
            needsMigration = false
            try? persist()
        }
    }

    /// Adminisztrátor által feltöltött tartalom (pl. projektcsomag): a benne lévő minden szkriptes .web jóváhagyott.
    /// `prefix`: a mappa útvonala az adatkönyvtárhoz képest.
    package func approveAll(in folder: URL, prefix: [String], by user: String, now: Date = Date()) {
        lock.withLock {
            for (directory, path) in Self.webFolders(in: folder, prefix: prefix) {
                let current = statusLocked(directory, path: path, maxAge: 0)
                guard current.scripted, !approvedSet.contains(current.fingerprint) else { continue }
                saved.approved.removeAll { $0.path == path }
                saved.approved.append(Approval(fingerprint: current.fingerprint, path: path, by: user, date: now.timeIntervalSince1970))
                approvedSet = Set(saved.approved.map(\.fingerprint))
                saved.pending.removeAll { $0.path == path }
            }
            try? persist()
        }
    }

    /// A mappa .web mappái (rejtett mappák – lomtár, gyorsítótár – nélkül), az adatkönyvtárhoz képesti útvonallal
    /// (`prefix` + a mappán belüli útvonal). .web csak projekten belül lehet (az útvonal legalább kéttagú).
    static func webFolders(in folder: URL, prefix: [String]) -> [(URL, String)] {
        var found: [(URL, String)] = []
        func visit(_ url: URL, _ relative: [String]) {
            guard relative.count < 16 else { return }
            for name in ((try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? []).sorted() where !name.hasPrefix(".") {
                let child = url.appendingPathComponent(name, isDirectory: true)
                var info = stat()
                guard lstat(child.path, &info) == 0, (info.st_mode & S_IFMT) == S_IFDIR else { continue }
                if name.lowercased().hasSuffix(".web"), relative.count >= 1 {
                    found.append((child, (relative + [name]).joined(separator: "/")))
                } else {
                    visit(child, relative + [name])
                }
            }
        }
        visit(folder, prefix)
        return found
    }

    // MARK: Bejárás

    private func statusLocked(_ directory: URL, path: String, maxAge: TimeInterval) -> Status {
        let now = Date()
        let scan: (fingerprint: String, scripts: [String], count: Int, external: Bool)
        if maxAge > 0, let hit = folderCache[path], now.timeIntervalSince(hit.checked) < maxAge {
            scan = (hit.fingerprint, hit.scripts, hit.count, hit.external)
        } else {
            scan = walk(directory)
            if folderCache.count > 2_000 { folderCache.removeAll() }
            folderCache[path] = (now, scan.fingerprint, scan.scripts, scan.count, scan.external)
        }
        let approved = approvedSet.contains(scan.fingerprint) || projectAllowedLocked(path)
        // A jóváhagyásra váró lista követi az állapotot.
        let waiting = scan.count > 0 && !approved
        let index = saved.pending.firstIndex { $0.path == path }
        if waiting {
            let entry = Pending(path: path, fingerprint: scan.fingerprint, scripts: scan.scripts, scriptCount: scan.count,
                                date: index.map { saved.pending[$0].fingerprint == scan.fingerprint ? saved.pending[$0].date : now.timeIntervalSince1970 }
                                    ?? now.timeIntervalSince1970, external: scan.external ? true : nil)
            if let index {
                if saved.pending[index] != entry { saved.pending[index] = entry; try? persist() }
            } else {
                saved.pending.append(entry)
                try? persist()
            }
        } else if let index {
            saved.pending.remove(at: index)
            try? persist()
        }
        return Status(fingerprint: scan.fingerprint, scripts: scan.scripts, scriptCount: scan.count, approved: approved, external: scan.external)
    }

    private func walk(_ directory: URL) -> (fingerprint: String, scripts: [String], count: Int, external: Bool) {
        var entries: [(relative: String, url: URL, key: FileKey)] = []
        func visit(_ url: URL, _ relative: [String]) {
            guard relative.count < 32, entries.count < Self.fileLimit else { return }
            for name in ((try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? []) where !name.hasPrefix(".") {
                let child = url.appendingPathComponent(name)
                var info = stat()
                guard lstat(child.path, &info) == 0 else { continue }
                switch info.st_mode & S_IFMT {
                case S_IFDIR: visit(child, relative + [name])
                case S_IFREG:
                    // A dobozok képei (`_kepek/*.webp|png`, WorksheetStore.webSnapshotFolder) nem a weboldal tartalma: új kép
                    // nem ad új változatot (nincs újratöltés, a szkript-jóváhagyás marad). Más fájl ott is számít.
                    if relative == [WorksheetStore.webSnapshotFolder], ["webp", "png"].contains((name as NSString).pathExtension.lowercased()) { continue }
                    guard entries.count < Self.fileLimit else { return }
                    entries.append(((relative + [name]).joined(separator: "/"), child, Self.key(info)))
                default: continue
                }
            }
        }
        visit(directory, [])
        entries.sort { $0.relative < $1.relative }
        var digest = SHA256()
        var scripts: [String] = []
        var count = 0
        var external = false
        for entry in entries {
            let (hash, scripted, outside) = fileState(entry.url, key: entry.key)
            digest.update(data: Data((entry.relative + "\u{0}" + hash + "\n").utf8))
            external = external || outside
            if scripted || outside {
                count += 1
                if scripts.count < Self.listLimit { scripts.append(entry.relative) }
            }
        }
        if entries.count >= Self.fileLimit { digest.update(data: Data("truncated".utf8)) }
        return (digest.finalize().map { String(format: "%02x", $0) }.joined(), scripts, count, external)
    }

    private static func key(_ info: stat) -> FileKey {
        #if canImport(Darwin)
        let seconds = Int64(info.st_mtimespec.tv_sec), nanos = Int64(info.st_mtimespec.tv_nsec)
        #else
        let seconds = Int64(info.st_mtim.tv_sec), nanos = Int64(info.st_mtim.tv_nsec)
        #endif
        return FileKey(size: Int64(info.st_size), modified: seconds * 1_000_000_000 + nanos, inode: UInt64(info.st_ino))
    }

    private func fileState(_ url: URL, key: FileKey) -> (hash: String, scripted: Bool, external: Bool) {
        if let hit = fileCache[url.path], hit.key == key { return (hit.hash, hit.scripted, hit.external) }
        let ext = url.pathExtension.lowercased()
        var digest = SHA256()
        var scripted = Self.scriptExtensions.contains(ext)
        let markup = Self.markupExtensions.contains(ext), style = Self.styleExtensions.contains(ext)
        var sample = Data()
        if let handle = try? FileHandle(forReadingFrom: url) {
            defer { try? handle.close() }
            while let chunk = try? handle.read(upToCount: 1 << 20), !chunk.isEmpty {
                digest.update(data: chunk)
                if markup || style, sample.count < Self.scanLimit { sample.append(chunk) }
            }
        } else {
            digest.update(data: Data("unreadable".utf8))
        }
        if markup { scripted = scripted || key.size > Int64(Self.scanLimit) || Self.containsScript(sample) }
        let external = (markup || style) && Self.containsExternal(sample)
        let hash = digest.finalize().map { String(format: "%02x", $0) }.joined()
        if fileCache.count > 100_000 { fileCache.removeAll() }
        fileCache[url.path] = (key, hash, scripted, external)
        return (hash, scripted, external)
    }

    /// Szkript a jelölőnyelvű fájlban: `<script>`, eseménykezelő attribútum (`onclick=` …), `javascript:` cím.
    static func containsScript(_ data: Data) -> Bool {
        let text = String(decoding: data, as: UTF8.self)
        let pattern = #"(?i)<script[\s>/]|<[a-z][^>]*[\s/"']on[a-z]+\s*=|=\s*["']?\s*javascript\s*:"#
        return text.range(of: pattern, options: .regularExpression) != nil
    }

    /// Külső címről betöltött erőforrás a jelölőnyelvű vagy CSS fájlban (`externalReferences`).
    static func containsExternal(_ data: Data) -> Bool {
        !externalReferences(in: String(decoding: data, as: UTF8.self), limit: 1).isEmpty
    }

    static let externalTag = try! NSRegularExpression(pattern:
        #"<(link|script|img|image|source|video|audio|track|iframe|frame|embed|object|input|use|feimage)\b[^>]*>"#, options: [.caseInsensitive])
    static let externalAttribute = try! NSRegularExpression(pattern:
        #"\s(?:src|href|xlink:href|srcset|imagesrcset|poster|data)\s*=\s*["']?\s*((?:https?:)?//[^"'\s>]+)"#, options: [.caseInsensitive])
    /// `<link>`: csak a betöltő kapcsolat számít (a `preconnect`, `canonical`, `alternate` … nem tölt be semmit).
    static let loadingRel = try! NSRegularExpression(pattern:
        #"\srel\s*=\s*["']?[^"'>]*\b(?:stylesheet|icon|preload|modulepreload|prefetch|manifest|apple-touch-icon)\b"#, options: [.caseInsensitive])
    static let externalStyle = try! NSRegularExpression(pattern:
        #"url\(\s*["']?\s*((?:https?:)?//[^"')\s]+)|@import\s+["']\s*((?:https?:)?//[^"']+)"#, options: [.caseInsensitive])

    /// A szövegben (HTML, SVG, CSS) külső címről betöltött erőforrások címei: betöltő elem `src` / `href` / `srcset` …
    /// attribútuma, CSS `url(…)` és `@import`. Hivatkozás (`<a href>`), űrlap, `preconnect` nem számít.
    package static func externalReferences(in text: String, limit: Int = 10) -> [String] {
        let source = text as NSString
        let whole = NSRange(location: 0, length: source.length)
        var found: [String] = []
        for tag in externalTag.matches(in: text, range: whole) {
            guard found.count < limit else { return found }
            let markup = source.substring(with: tag.range)
            let range = NSRange(location: 0, length: (markup as NSString).length)
            if source.substring(with: tag.range(at: 1)).lowercased() == "link", loadingRel.firstMatch(in: markup, range: range) == nil { continue }
            if let attribute = externalAttribute.firstMatch(in: markup, range: range) {
                found.append((markup as NSString).substring(with: attribute.range(at: 1)))
            }
        }
        for match in externalStyle.matches(in: text, range: whole) {
            guard found.count < limit else { return found }
            let group = match.range(at: 1).location != NSNotFound ? match.range(at: 1) : match.range(at: 2)
            found.append(source.substring(with: group))
        }
        return found
    }

    private func persist() throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(saved).write(to: file, options: .atomic)
    }
}

package enum WebScriptsError: Error, AbortError {
    case changed
    package var status: HTTPResponseStatus { .conflict }
    package var reason: String { "A weboldal tartalma közben megváltozott; nézd meg újra, mielőtt jóváhagyod." }
}
