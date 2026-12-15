import Foundation
import Crypto
import Vapor
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

/// Mit tehetnek egy projekt .web oldalai (2026-12-15): **egy projekt, egy beállítás** – minden mostani, későbbi és módosított
/// oldalra, minden munkalapon. Oldalankénti jóváhagyás nincs. Az adminisztrátor állítja (`DocumentPolicy.webAllow`).
/// A nyers érték a beállításfájlba és az űrlapokba kerül, ne változzon.
package enum WebPermission: String, CaseIterable, Sendable {
    /// Az oldal saját JavaScriptje (a .web mappából, beágyazva, eseménykezelőben).
    case scripts
    /// Külső stíluslap, betű, kép, média.
    case assets
    /// Külső szkript (CDN, pl. Tailwind); JavaScript nélkül nincs értelme.
    case libraries
    /// Kérés külső címre (API, WebSocket, űrlap küldése kifelé); JavaScript nélkül nincs értelme.
    case data
    /// Beágyazott külső oldal (iframe).
    case frames
    /// Űrlap küldése.
    case forms
    /// `alert`, `confirm`, `prompt`; JavaScript nélkül nincs értelme.
    case modals
    /// Új lap nyitása (`target="_blank"`, `window.open`).
    case popups
    /// Letöltés.
    case downloads
    /// Teljes képernyő.
    case fullscreen

    package typealias Set = Swift.Set<WebPermission>
    /// Belső: JavaScript, űrlap, párbeszédablak; külső forrás nélkül (saját lapon megnyitva az oldal átléphet külső címre).
    package static let own: Set = [.scripts, .forms, .modals]
    package static let all = Set(allCases)
    /// A korábbi, egyetlen kapcsolós projektengedély (`webScripts: true`) tartalma.
    static let legacy: Set = [.scripts, .assets, .libraries, .data, .frames]

    /// A tárolt nevekből; az ismeretlen név kimarad. JavaScript nélkül a csak vele értelmes engedélyek is.
    package static func parse(_ names: [String]) -> Set {
        let set = Set(names.compactMap(WebPermission.init(rawValue:)))
        return set.contains(.scripts) ? set : set.subtracting([.libraries, .data, .modals])
    }
    /// Állandó sorrendű nevek a beállításfájlba.
    package static func names(_ set: Set) -> [String] { allCases.filter(set.contains).map(\.rawValue) }
}

/// A .web oldalak és a projektjük engedélye: mit használ egy oldal, és ebből mi nincs megengedve.
///
/// - A tiltást a CSP adja (`WebAsset.response`), a felismeréstől függetlenül: engedély nélkül csak a szerkesztő hídja fut,
///   külső forrás nincs. Megengedve is csak a saját .web mappa szkriptjei futnak, a `../` fájlok nem.
/// - A felismerés (`Status.needs`) csak a jelzéshez kell: a doboz ikonja, és az Admin listája azokról a projektekről,
///   amelyekről még nincs döntés, de van mit engedélyezni bennük.
/// - Az oldal **tartalmi ujjlenyomata** (a rejtett fájlokon kívül minden közönséges fájl útvonala és SHA-256-ja) a változás
///   jelzéséhez kell (képek, gyorsítótár).
/// - A váró lista az adatkönyvtár gyökerében van (`.web-pending.json`), ahová a projektek szerkesztői nem írhatnak. A korábbi,
///   oldalankénti jóváhagyások fájlja (`.web-approvals.json`) nem számít többé; a szerver nem nyúl hozzá.
package final class WebScripts: @unchecked Sendable {
    /// A doboz jelzése: minden megengedett, amit az oldal használ / a projekt beállítása valamit nem enged.
    package enum State: String, Codable, Sendable { case approved, pending }

    package struct Status: Sendable, Equatable {
        package let fingerprint: String
        /// Engedélyt igénylő fájlok – szkript vagy külső hivatkozás – (a .web mappán belüli útvonal), legfeljebb
        /// `listLimit` darab.
        package let scripts: [String]
        /// Az összes engedélyt igénylő fájl száma.
        package let scriptCount: Int
        /// Amit az oldal fájljai láthatóan használnak (`scripts`, `assets`, `libraries`, `frames`).
        package let needs: WebPermission.Set
        /// A projekt beállítása.
        package let allowed: WebPermission.Set
        /// Amit az oldal használna, de a projekt nem enged.
        package var missing: WebPermission.Set { needs.subtracting(allowed) }
        /// Tölt-e be ténylegesen külső címről (a szerveres kép ezt nem éri el).
        package var external: Bool { !needs.intersection(allowed).isDisjoint(with: [.assets, .libraries, .frames]) }
        /// A doboz jelzése: nincs mit engedélyezni → nil.
        package var state: State? { needs.isEmpty ? nil : missing.isEmpty ? .approved : .pending }
    }

    /// Oldal, amely a projekt beállítása szerint nem engedett dolgot használ.
    package struct Pending: Codable, Sendable, Equatable {
        package var path: String
        package var fingerprint: String
        package var scripts: [String]
        package var scriptCount: Int
        package var date: Double
        /// Ami hiányzik neki (`WebPermission` nevek; régi bejegyzésben nincs).
        package var missing: [String]?
    }

    private struct Saved: Codable {
        var pending: [Pending] = []
        init() {}
        init(from decoder: any Decoder) throws {
            pending = (try? decoder.container(keyedBy: CodingKeys.self).decode([Pending].self, forKey: .pending)) ?? []
        }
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
    private var projectCache: [String: (key: FileKey, allowed: WebPermission.Set?)] = [:]
    private struct FileKey: Equatable { let size: Int64; let modified: Int64; let inode: UInt64 }
    private var fileCache: [String: (key: FileKey, hash: String, needs: WebPermission.Set)] = [:]
    private var folderCache: [String: (checked: Date, fingerprint: String, scripts: [String], count: Int, needs: WebPermission.Set)] = [:]

    package init(root: URL) {
        self.root = root
        file = root.appendingPathComponent(".web-pending.json")
        saved = (try? JSONDecoder().decode(Saved.self, from: Data(contentsOf: file))) ?? Saved()
    }

    /// A .web mappa állapota. `path`: az adatkönyvtárhoz képesti útvonal (`projekt/mappa/név.web`); `maxAge`: ennél
    /// régebbi bejárást megismétel (0: mindig friss).
    package func status(of directory: URL, path: String, maxAge: TimeInterval = freshness) -> Status {
        lock.withLock { statusLocked(directory, path: path, maxAge: maxAge) }
    }

    /// A még el nem döntött projektek (nincs `webAllow`) oldalai, amelyeknek engedély kellene; a közben eltűnt (átnevezett,
    /// törölt) mappák kikerülnek. Ha az adminisztrátor már döntött a projektről, az oldalai nem várnak semmire.
    package func pending() -> [Pending] {
        lock.withLock {
            let files = FileManager.default
            let before = saved.pending.count
            saved.pending.removeAll { entry in
                var isDirectory: ObjCBool = false
                return !files.fileExists(atPath: root.appendingPathComponent(entry.path).path, isDirectory: &isDirectory) || !isDirectory.boolValue
            }
            if saved.pending.count != before { try? persist() }
            return saved.pending.filter { projectLocked($0.path) == nil }
        }
    }

    /// A projekt beállítása (`path`: a projekt neve, vagy egy azon belüli útvonal); nil: még nincs döntés (semmi nem megengedett).
    package func project(_ path: String) -> WebPermission.Set? { lock.withLock { projectLocked(path) } }

    /// A projekt .web mappái újra bejárva (a beállítása megváltozott), a váró lista ehhez igazodik. Eredmény: az oldalak
    /// útvonala (`projekt/mappa/név.web`) és állapota.
    @discardableResult
    package func rescan(project: String) -> [(path: String, state: State?)] {
        lock.withLock {
            Self.webFolders(in: root.appendingPathComponent(project, isDirectory: true), prefix: [project]).map { directory, path in
                (path, statusLocked(directory, path: path, maxAge: 0).state)
            }
        }
    }

    /// Induláskor, háttérben: minden .web bejárása, hogy az Admin listája olyan projektet is mutasson, amelynek a lapját még
    /// senki nem nyitotta meg. Mappánként külön zárral: közben az oldalak kiszolgálása megy.
    package func scanAll() {
        for (directory, path) in Self.webFolders(in: root, prefix: []) { _ = status(of: directory, path: path) }
    }

    /// A projekt beállításfájljából (`.settings.json`), a fájl mérete / ideje / inode-ja szerint gyorsítótárazva. Nem a
    /// `WorksheetStore` zárján át: az állapotot záron belül és kívül is kérik.
    private func projectLocked(_ path: String) -> WebPermission.Set? {
        guard let project = path.split(separator: "/").first.map(String.init), !project.hasPrefix("."), !project.contains("\\") else { return nil }
        let url = root.appendingPathComponent(project, isDirectory: true).appendingPathComponent(".settings.json", isDirectory: false)
        var info = stat()
        guard lstat(url.path, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG else { projectCache[project] = nil; return nil }
        let key = Self.key(info)
        if let hit = projectCache[project], hit.key == key { return hit.allowed }
        struct Rule: Decodable { var webAllow: [String]?; var webScripts: Bool? }
        let rule = try? JSONDecoder().decode(Rule.self, from: Data(contentsOf: url))
        let allowed = Self.allowed(names: rule?.webAllow, legacy: rule?.webScripts)
        projectCache[project] = (key, allowed)
        return allowed
    }

    /// A tárolt beállítás: az új lista, vagy a korábbi egyetlen kapcsoló (`webScripts`).
    static func allowed(names: [String]?, legacy: Bool?) -> WebPermission.Set? {
        names.map(WebPermission.parse) ?? (legacy == true ? WebPermission.legacy : nil)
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
        let scan: (fingerprint: String, scripts: [String], count: Int, needs: WebPermission.Set)
        if maxAge > 0, let hit = folderCache[path], now.timeIntervalSince(hit.checked) < maxAge {
            scan = (hit.fingerprint, hit.scripts, hit.count, hit.needs)
        } else {
            scan = walk(directory)
            if folderCache.count > 2_000 { folderCache.removeAll() }
            folderCache[path] = (now, scan.fingerprint, scan.scripts, scan.count, scan.needs)
        }
        let status = Status(fingerprint: scan.fingerprint, scripts: scan.scripts, scriptCount: scan.count, needs: scan.needs,
                            allowed: projectLocked(path) ?? [])
        // A váró lista követi az állapotot.
        let waiting = status.state == .pending
        let index = saved.pending.firstIndex { $0.path == path }
        if waiting {
            let entry = Pending(path: path, fingerprint: scan.fingerprint, scripts: scan.scripts, scriptCount: scan.count,
                                date: index.map { saved.pending[$0].fingerprint == scan.fingerprint ? saved.pending[$0].date : now.timeIntervalSince1970 }
                                    ?? now.timeIntervalSince1970, missing: WebPermission.names(status.missing))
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
        return status
    }

    private func walk(_ directory: URL) -> (fingerprint: String, scripts: [String], count: Int, needs: WebPermission.Set) {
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
                    // nem ad új változatot (nincs újratöltés). Más fájl ott is számít.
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
        var needs: WebPermission.Set = []
        for entry in entries {
            let (hash, used) = fileState(entry.url, key: entry.key)
            digest.update(data: Data((entry.relative + "\u{0}" + hash + "\n").utf8))
            needs.formUnion(used)
            if !used.isEmpty {
                count += 1
                if scripts.count < Self.listLimit { scripts.append(entry.relative) }
            }
        }
        if entries.count >= Self.fileLimit { digest.update(data: Data("truncated".utf8)) }
        return (digest.finalize().map { String(format: "%02x", $0) }.joined(), scripts, count, needs)
    }

    private static func key(_ info: stat) -> FileKey {
        #if canImport(Darwin)
        let seconds = Int64(info.st_mtimespec.tv_sec), nanos = Int64(info.st_mtimespec.tv_nsec)
        #else
        let seconds = Int64(info.st_mtim.tv_sec), nanos = Int64(info.st_mtim.tv_nsec)
        #endif
        return FileKey(size: Int64(info.st_size), modified: seconds * 1_000_000_000 + nanos, inode: UInt64(info.st_ino))
    }

    private func fileState(_ url: URL, key: FileKey) -> (hash: String, needs: WebPermission.Set) {
        if let hit = fileCache[url.path], hit.key == key { return (hit.hash, hit.needs) }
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
        var needs: WebPermission.Set = markup || style ? Self.externalNeeds(in: String(decoding: sample, as: UTF8.self)) : []
        if scripted { needs.insert(.scripts) }
        let hash = digest.finalize().map { String(format: "%02x", $0) }.joined()
        if fileCache.count > 100_000 { fileCache.removeAll() }
        fileCache[url.path] = (key, hash, needs)
        return (hash, needs)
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

    /// Milyen engedély kell a külső hivatkozásokhoz: szkript, beágyazott oldal, vagy egyéb (stílus, betű, kép, média).
    static func externalNeeds(in text: String) -> WebPermission.Set {
        let source = text as NSString, whole = NSRange(location: 0, length: source.length)
        var needs: WebPermission.Set = externalStyle.firstMatch(in: text, range: whole) == nil ? [] : [.assets]
        for tag in externalTag.matches(in: text, range: whole) {
            guard externalAddress(of: tag, in: source) != nil else { continue }
            switch source.substring(with: tag.range(at: 1)).lowercased() {
            case "script": needs.formUnion([.scripts, .libraries])
            case "iframe", "frame", "embed", "object": needs.insert(.frames)
            default: needs.insert(.assets)
            }
            if needs.count == 4 { break }
        }
        return needs
    }

    /// A betöltő elem külső címe (nil: nem külső, vagy nem tölt be semmit).
    private static func externalAddress(of tag: NSTextCheckingResult, in source: NSString) -> String? {
        let markup = source.substring(with: tag.range), range = NSRange(location: 0, length: (markup as NSString).length)
        if source.substring(with: tag.range(at: 1)).lowercased() == "link", loadingRel.firstMatch(in: markup, range: range) == nil { return nil }
        return externalAttribute.firstMatch(in: markup, range: range).map { (markup as NSString).substring(with: $0.range(at: 1)) }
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
            if let address = externalAddress(of: tag, in: source) { found.append(address) }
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
