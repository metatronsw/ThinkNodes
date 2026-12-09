import Foundation
import Vapor
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

/// Meglévő .web oldal frissítése (docs/web-frissites-plan.md 1.): teljes csere ZIP-ből (a régi változat a lomtárba
/// kerül), illetve fájlok összefésülése (azonos nevű fájl cseréje, új fájl felvétele). Jog: a .web kezelője (mint az
/// átnevezésnél és a lomtárba tételnél). A doboz linkje, a .web neve és publikus joga (`.settings.json`) marad.
package struct WebUpdateResult: Content, Sendable {
    /// A .web címe (`/projekt/…/név.web/`): a szerkesztők ezzel ismerik fel a rá mutató dobozokat.
    package let url: String
    /// A .web hivatkozása a projekten belül.
    package let reference: String
    /// JavaScript-állapot a frissítés után: "approved", "pending" vagy nil (nincs szkript).
    package let scripts: String?
    /// Összefésülésnél az írt fájl útvonala a .web-en belül.
    package let file: String?
}

/// Egy .web tartalma az oldaltérképhez (docs/web-frissites-plan.md 5.).
package struct WebContents: Sendable {
    package struct Entry: Sendable {
        /// Útvonal a .web-en belül (szegmensek).
        package let path: [String]
        package let size: Int64
        package let modified: Date?
        /// Mappánál a tartalma (mappák elöl), fájlnál nil.
        package let children: [Entry]?
        package var name: String { path.last ?? "" }
        /// Az elemek száma a részfában (önmagával együtt nem).
        package var count: Int { (children ?? []).reduce(0) { $0 + 1 + $1.count } }
    }
    /// A .web hivatkozása a projekten belül (`mappa/név.web`).
    package let reference: String
    /// A .web címe (`/projekt/…/név.web/`).
    package let url: String
    /// Kezelheti-e a kérő (feltöltés, átnevezés, lomtárba).
    package let manageable: Bool
    package let entries: [Entry]
    /// A korlát miatt kimaradt elemek száma.
    package let omitted: Int
    /// Nyilvános-e a .web (belépés nélkül is megnézhető; az oldaltérkép kapcsolójához).
    package var publicWeb = false
}

extension WorksheetStore {
    /// Egy fájl legfeljebb ekkora lehet az összefésülésnél (mint a ZIP).
    package static let webFileLimit = WebArchive.maximumArchive

    private func managedWeb(project: String, reference: WebPresentationReference, user: User?, unlocks: Set<String>) throws -> WebContext {
        if try readSettings().requireLogin && user == nil { throw Abort(.unauthorized) }
        guard let web = try webContext(project: project, reference: reference, user: user, unlocks: unlocks) else { throw Abort(.notFound) }
        guard web.manageable else { throw Abort(.forbidden, reason: "A weboldalt csak a projekt adminisztrátora és szerkesztői frissíthetik.") }
        return web
    }

    private func finishWebUpdate(_ directory: URL, project: String, reference: WebPresentationReference, user: User?, file: String? = nil,
                                 approve: Bool = true) -> WebUpdateResult {
        let page = webPath(project, reference)
        scheduleWebThumbnailsLocked(reference: reference.relativePath, project: project)
        // Adminisztrátor frissítése jóváhagyott marad (a szkriptjei futnak); másé a tartalomhoz kötött szabály szerint vár.
        // `approve: false` (MCP): az AI frissítése után a szkript jóváhagyásra vár, adminisztrátor tokenjével is.
        if approve, let user, user.role == .admin {
            _ = try? webScripts.approve(directory, path: page, by: user.name)
        }
        let state = webScripts.status(of: directory, path: page, maxAge: 0).state?.rawValue
        return WebUpdateResult(url: reference.url(in: project), reference: reference.relativePath, scripts: state, file: file)
    }

    /// Kezelési jog a .web-en (a feltöltés beolvasása előtt ellenőrizve).
    /// A .web külső webbetűinek tükrözése (WebFonts, import után, a záron kívül: hálózati letöltés). A szerver csak betűket
    /// és rájuk mutató hivatkozásokat ír, ezért a szkriptek jóváhagyása (ha volt) a jóváhagyójával megmarad. Ha került be
    /// betű: a .web címe és a szkriptállapot (a nyitott szerkesztők jelzéséhez), különben nil.
    package func mirrorWebFonts(project: String, reference raw: String, fetch: @escaping WebFonts.Fetch) async -> (url: String, scripts: String?)? {
        guard let reference = try? WebPresentationReference(raw), let directory = webDirectory(project: project, reference: raw) else { return nil }
        let path = webPath(project, reference)
        let before = webScripts.status(of: directory, path: path, maxAge: 0)
        let approver = before.approved ? webScripts.approver(of: before.fingerprint) : nil
        guard await WebFonts.mirror(in: directory, fetch: fetch) > 0 else { return nil }
        let after = approver.flatMap { try? webScripts.approve(directory, path: path, by: $0) } ?? webScripts.status(of: directory, path: path, maxAge: 0)
        return (reference.url(in: project), after.state?.rawValue)
    }

    package func requireWebManageable(project: String, reference: String, user: User?, unlocks: Set<String>) throws {
        let reference = try WebPresentationReference(reference)
        _ = try lock.withLock { try managedWeb(project: project, reference: reference, user: user, unlocks: unlocks) }
    }

    /// Teljes csere: a ZIP-ből kicsomagolt weboldal a régi helyére áll, a régi a projekt lomtárába kerül.
    package func replaceWeb(_ bytes: Data, project: String, reference rawReference: String, user: User?, unlocks: Set<String>,
                            approve: Bool = true) throws -> WebUpdateResult {
        guard bytes.count <= WebArchive.maximumArchive else { throw Abort(.payloadTooLarge, reason: "A ZIP legfeljebb 100 MiB lehet.") }
        guard bytes.starts(with: [0x50, 0x4b, 0x03, 0x04]) else { throw Abort(.unsupportedMediaType, reason: "A fájl nem ZIP.") }
        let reference = try WebPresentationReference(rawReference)
        let directory: URL = try lock.withLock { try managedWeb(project: project, reference: reference, user: user, unlocks: unlocks).directory }
        // A kicsomagolás lassú lehet: záron kívül, a .web melletti rejtett ideiglenes mappában (ugyanazon a köteten: a
        // csere átnevezés).
        let parent = directory.deletingLastPathComponent()
        let token = ".tn-upload-" + UUID().uuidString
        let archive = parent.appendingPathComponent(token + ".zip"), staging = parent.appendingPathComponent(token)
        defer { try? files.removeItem(at: archive); try? files.removeItem(at: staging) }
        try bytes.write(to: archive, options: .withoutOverwriting)
        let site = try WebArchive.extract(archive, into: staging)
        return try lock.withLock {
            let web = try managedWeb(project: project, reference: reference, user: user, unlocks: unlocks)
            try rejectLink(web.directory)
            // A publikus jog (és a .web többi beállítása) marad.
            let settings = web.directory.appendingPathComponent(".settings.json")
            if files.fileExists(atPath: settings.path) {
                try rejectLink(settings)
                try files.copyItem(at: settings, to: site.appendingPathComponent(".settings.json"))
            }
            // A dobozok képei (`_kepek`) a cserélt oldallal maradnak (a doboz képe a következő képkészítésig a régi).
            let pictures = web.directory.appendingPathComponent(Self.webSnapshotFolder, isDirectory: true)
            let carried = site.appendingPathComponent(Self.webSnapshotFolder, isDirectory: true)
            if files.fileExists(atPath: pictures.path), (try? rejectLink(pictures)) != nil {
                try? files.createDirectory(at: carried, withIntermediateDirectories: true)
                for name in (try? files.contentsOfDirectory(atPath: pictures.path)) ?? []
                    where ["webp", "png", "json"].contains((name as NSString).pathExtension.lowercased()) && !files.fileExists(atPath: carried.appendingPathComponent(name).path) {
                    try? files.copyItem(at: pictures.appendingPathComponent(name), to: carried.appendingPathComponent(name))
                }
            }
            let ctx = try context(WorksheetPath([project]))
            let trashed = try trashDestination(web.directory, in: ctx)
            try files.moveItem(at: web.directory, to: trashed)
            do {
                try files.moveItem(at: site, to: web.directory)
            } catch {
                try? files.moveItem(at: trashed, to: web.directory)
                throw error
            }
            // A régi változatból készült szerveroldali képek elavultak.
            for name in (try? files.contentsOfDirectory(atPath: parent.path)) ?? []
                where name.hasPrefix("." + web.directory.lastPathComponent + WebScreenshot.marker) {
                try? files.removeItem(at: parent.appendingPathComponent(name))
            }
            return finishWebUpdate(web.directory, project: project, reference: reference, user: user, approve: approve)
        }
    }

    /// Összefésülés: a `name` nevű fájl a .web-be kerül. Ha a gyökérben van ilyen nevű, azt cseréli; ha nincs, de egy
    /// almappában pontosan egy van, azt; különben új fájl a gyökérben. Több azonos nevű (gyökér nélkül): hiba.
    /// `folder`: a .web egy mappája (útvonal-szegmensek; üres: a gyökér) – ilyenkor pontosan oda kerül (az azonos nevű
    /// fájlt cseréli), keresés nélkül; a mappának léteznie kell (a .web mappa megnyitása, terv 5.).
    package func writeWebFile(_ bytes: Data, named name: String, project: String, reference rawReference: String,
                              folder: [String]? = nil, user: User?, unlocks: Set<String>, approve: Bool = true) throws -> WebUpdateResult {
        guard bytes.count <= Self.webFileLimit else { throw Abort(.payloadTooLarge, reason: "Egy fájl legfeljebb 100 MiB lehet.") }
        guard Self.validWebFileName(name) else { throw Abort(.badRequest, reason: "Érvénytelen fájlnév: \(name)") }
        let reference = try WebPresentationReference(rawReference)
        return try lock.withLock {
            let web = try managedWeb(project: project, reference: reference, user: user, unlocks: unlocks)
            try rejectLink(web.directory)
            let relative: [String]
            if let folder {
                guard try webEntryKind(folder, in: web.directory) == S_IFDIR else { throw Abort(.notFound, reason: "A mappa nem található.") }
                relative = folder + [name]
                if try webEntryKind(relative, in: web.directory) == S_IFDIR { throw Abort(.conflict, reason: "Ilyen nevű mappa már van.") }
                return try storeWebFile(bytes, relative: relative, web: web, project: project, reference: reference, user: user, approve: approve)
            }
            let matches = Self.webFiles(named: name, in: web.directory)
            if matches.contains([name]) { relative = [name] }
            else if matches.count == 1 { relative = matches[0] }
            else if matches.isEmpty { relative = [name] }
            else {
                throw Abort(.conflict, reason: "A weboldalban több „\(name)” nevű fájl van (" +
                    matches.prefix(5).map { $0.joined(separator: "/") }.joined(separator: ", ") + "); nem egyértelmű, melyiket kell cserélni.")
            }
            return try storeWebFile(bytes, relative: relative, web: web, project: project, reference: reference, user: user, approve: approve)
        }
    }

    /// A fájl írása a .web-be (zár alatt): atomi csere – ideiglenes rejtett fájl, majd átnevezés (a kérés közben nem lát
    /// félkész fájlt).
    private func storeWebFile(_ bytes: Data, relative: [String], web: WebContext, project: String, reference: WebPresentationReference,
                              user: User?, approve: Bool = true) throws -> WebUpdateResult {
        let destination = try webEntryURL(relative, in: web.directory)
        let target = destination.deletingLastPathComponent()
        let temporary = target.appendingPathComponent(".tn-upload-" + UUID().uuidString)
        try bytes.write(to: temporary, options: .withoutOverwriting)
        // A POSIX `rename` a meglévő fájlt egy lépésben cseréli (a FileManager-es csere Linuxon nem mindig atomi).
        guard rename(temporary.path, destination.path) == 0 else {
            try? files.removeItem(at: temporary)
            throw Abort(.internalServerError, reason: "A fájl nem írható: \(relative.joined(separator: "/"))")
        }
        return finishWebUpdate(web.directory, project: project, reference: reference, user: user, file: relative.joined(separator: "/"), approve: approve)
    }

    /// A .web egy elemének helye (minden szegmens ellenőrzött név, link nélkül). Üres útvonal: a .web gyökere.
    private func webEntryURL(_ relative: [String], in directory: URL) throws -> URL {
        var url = directory
        for part in relative {
            guard Self.validWebFileName(part) else { throw Abort(.badRequest, reason: "Érvénytelen név: \(part)") }
            url.appendPathComponent(part)
            try rejectLink(url)
        }
        return url
    }

    /// A .web egy elemének fajtája (`S_IFDIR`, `S_IFREG`), vagy nil, ha nincs ilyen (link nem számít).
    private func webEntryKind(_ relative: [String], in directory: URL) throws -> mode_t? {
        let url = try webEntryURL(relative, in: directory)
        var info = stat()
        guard lstat(url.path, &info) == 0 else { return nil }
        let kind = info.st_mode & S_IFMT
        return kind == S_IFDIR || kind == S_IFREG ? kind : nil
    }

    /// Új (üres) mappa a .web egy mappájában.
    package func createWebFolder(_ parent: [String], named name: String, project: String, reference rawReference: String,
                                 user: User?, unlocks: Set<String>, approve: Bool = true) throws -> WebUpdateResult {
        let name = name.trimmingCharacters(in: .whitespaces).precomposedStringWithCanonicalMapping
        guard Self.validWebFileName(name) else { throw Abort(.badRequest, reason: "Érvénytelen mappanév: \(name)") }
        let reference = try WebPresentationReference(rawReference)
        return try lock.withLock {
            let web = try managedWeb(project: project, reference: reference, user: user, unlocks: unlocks)
            guard try webEntryKind(parent, in: web.directory) == S_IFDIR else { throw Abort(.notFound) }
            guard try webEntryKind(parent + [name], in: web.directory) == nil else { throw Abort(.conflict, reason: "Ilyen nevű elem már van.") }
            try files.createDirectory(at: webEntryURL(parent + [name], in: web.directory), withIntermediateDirectories: false)
            return finishWebUpdate(web.directory, project: project, reference: reference, user: user, approve: approve)
        }
    }

    /// A .web egy fájljának vagy mappájának átnevezése (ugyanabban a mappában). A HTML hivatkozásai nem követik.
    package func renameWebEntry(_ relative: [String], to newName: String, project: String, reference rawReference: String,
                                user: User?, unlocks: Set<String>) throws -> WebUpdateResult {
        let newName = newName.trimmingCharacters(in: .whitespaces).precomposedStringWithCanonicalMapping
        guard !relative.isEmpty, Self.validWebFileName(newName) else { throw Abort(.badRequest, reason: "Érvénytelen név: \(newName)") }
        let reference = try WebPresentationReference(rawReference)
        return try lock.withLock {
            let web = try managedWeb(project: project, reference: reference, user: user, unlocks: unlocks)
            guard try webEntryKind(relative, in: web.directory) != nil else { throw Abort(.notFound) }
            let target = Array(relative.dropLast()) + [newName]
            if target == relative { return finishWebUpdate(web.directory, project: project, reference: reference, user: user) }
            // Kis- és nagybetű-csere ugyanazon a néven (kis-nagybetű-érzéketlen kötet): megengedett.
            if relative.last!.lowercased() != newName.lowercased(), try webEntryKind(target, in: web.directory) != nil {
                throw Abort(.conflict, reason: "Ilyen nevű elem már van.")
            }
            try files.moveItem(at: webEntryURL(relative, in: web.directory), to: webEntryURL(target, in: web.directory))
            return finishWebUpdate(web.directory, project: project, reference: reference, user: user, file: target.joined(separator: "/"))
        }
    }

    /// A .web egy fájlja vagy mappája a projekt lomtárába (onnan visszaállítható az eredeti helyére).
    package func trashWebEntry(_ relative: [String], project: String, reference rawReference: String,
                               user: User?, unlocks: Set<String>) throws -> WebUpdateResult {
        guard !relative.isEmpty else { throw Abort(.badRequest) }
        let reference = try WebPresentationReference(rawReference)
        return try lock.withLock {
            let web = try managedWeb(project: project, reference: reference, user: user, unlocks: unlocks)
            guard try webEntryKind(relative, in: web.directory) != nil else { throw Abort(.notFound) }
            let source = try webEntryURL(relative, in: web.directory)
            let destination = try webPartTrashDestination(source, web: web.directory, in: context(WorksheetPath([project])))
            try files.moveItem(at: source, to: destination)
            return finishWebUpdate(web.directory, project: project, reference: reference, user: user)
        }
    }

    /// Egy szövegfájl tartalma a .web-ből (aki olvashatja): az MCP `read_web` eszközéhez.
    package func webText(_ relative: [String], project: String, reference rawReference: String, user: User?, unlocks: Set<String>,
                         limit: Int = 200_000) throws -> String {
        let reference = try WebPresentationReference(rawReference)
        return try lock.withLock {
            guard let web = try webContext(project: project, reference: reference, user: user, unlocks: unlocks) else { throw Abort(.notFound) }
            try web.access.authorize(user, unlocks: unlocks)
            guard !relative.isEmpty, try webEntryKind(relative, in: web.directory) == S_IFREG else { throw Abort(.notFound) }
            let data = try Data(contentsOf: try webEntryURL(relative, in: web.directory))
            guard data.count <= limit else { throw Abort(.payloadTooLarge, reason: "A fájl túl nagy a beolvasáshoz.") }
            guard let text = String(data: data, encoding: .utf8) else { throw Abort(.unsupportedMediaType, reason: "A fájl nem szöveg.") }
            return text
        }
    }

    /// A .web szkriptállapota: "approved", "pending" vagy nil (nincs szkript), és a szkriptes fájlok.
    package func webScriptState(project: String, reference rawReference: String) -> (state: String?, files: [String]) {
        guard let reference = try? WebPresentationReference(rawReference), let directory = webDirectory(project: project, reference: rawReference) else { return (nil, []) }
        let status = webScripts.status(of: directory, path: webPath(project, reference), maxAge: 0)
        return (status.state?.rawValue, status.scripts)
    }

    /// Fájlcsomag (.zip) a lap mappájának fájljai közé: minden közönséges fájl a saját nevén (a ZIP mappái nélkül), a
    /// melléklet szabályai szerint (típus, 12 MiB). A már létező nevű és a nem támogatott fájl kimarad (`skipped`).
    package func importFileArchive(_ bytes: Data, at path: WorksheetPath, user: User?, unlocks: Set<String>,
                                   limit: Int = 200) throws -> (stored: [String], skipped: [(name: String, reason: String)]) {
        guard bytes.count <= WebArchive.maximumArchive else { throw Abort(.payloadTooLarge, reason: "A ZIP legfeljebb 100 MiB lehet.") }
        guard bytes.starts(with: [0x50, 0x4b, 0x03, 0x04]) else { throw Abort(.unsupportedMediaType, reason: "A fájl nem ZIP.") }
        let directory: URL = try lock.withLock {
            if try readSettings().requireLogin && user == nil { throw Abort(.unauthorized) }
            let ctx = try context(path)
            guard accessLocked(ctx, user: user, unlocks: unlocks).editable else { throw Abort(.forbidden) }
            return ctx.directory
        }
        let token = ".tn-upload-" + UUID().uuidString
        let archive = directory.appendingPathComponent(token + ".zip"), staging = directory.appendingPathComponent(token)
        defer { try? files.removeItem(at: archive); try? files.removeItem(at: staging) }
        try bytes.write(to: archive, options: .withoutOverwriting)
        try WebArchive.extractSafely(archive, into: staging, maximumEntries: 2_000, maximumExtracted: 300 * 1024 * 1024,
                                     sizeMessage: "A kicsomagolt fájlok legfeljebb 300 MiB lehetnek.")
        var found: [URL] = []
        if let walker = files.enumerator(at: staging, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles]) {
            for case let url as URL in walker where (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true { found.append(url) }
        }
        found.sort { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
        var stored: [String] = [], skipped: [(name: String, reason: String)] = []
        for url in found {
            let name = url.lastPathComponent.precomposedStringWithCanonicalMapping
            guard stored.count < limit else { skipped.append((name, "too many files (max \(limit) per ZIP)")); continue }
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            guard size <= 12 * 1024 * 1024 else { skipped.append((name, "larger than 12 MiB")); continue }
            do {
                try storeAttachment(try Data(contentsOf: url), named: name, at: path, user: user, unlocks: unlocks)
                stored.append(name)
            } catch let error as any AbortError {
                skipped.append((name, error.status == .conflict ? "a file of this name already exists" : error.reason))
            }
        }
        return (stored, skipped)
    }

    /// A .web tartalma az oldaltérképhez (aki olvashatja); rejtett elemek, beállításfájl és linkek nélkül. Legfeljebb
    /// `limit` elem és 8 mélység; a többi kimarad (`omitted`).
    package func webContents(project: String, reference rawReference: String, user: User?, unlocks: Set<String>, limit: Int = 600) throws -> WebContents? {
        let reference = try WebPresentationReference(rawReference)
        return try lock.withLock {
            guard let web = try webContext(project: project, reference: reference, user: user, unlocks: unlocks) else { return nil }
            try web.access.authorize(user, unlocks: unlocks)
            var count = 0, omitted = 0
            func visit(_ url: URL, _ relative: [String]) -> [WebContents.Entry] {
                var entries: [WebContents.Entry] = []
                let names = ((try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? [])
                    .filter { !$0.hasPrefix(".") }.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
                for name in names {
                    let child = url.appendingPathComponent(name)
                    var info = stat()
                    guard lstat(child.path, &info) == 0 else { continue }
                    let kind = info.st_mode & S_IFMT
                    guard kind == S_IFDIR || kind == S_IFREG else { continue }
                    guard count < limit, relative.count < 8 else { omitted += 1; continue }
                    count += 1
                    let path = relative + [name.precomposedStringWithCanonicalMapping]
                    #if canImport(Darwin)
                    let seconds = TimeInterval(info.st_mtimespec.tv_sec)
                    #else
                    let seconds = TimeInterval(info.st_mtim.tv_sec)
                    #endif
                    // A dátum nélküli ZIP-ből kicsomagolt fájl ideje 1980 körüli: az nem látszik.
                    entries.append(.init(path: path, size: Int64(info.st_size), modified: seconds > 347_155_200 ? Date(timeIntervalSince1970: seconds) : nil,
                                         children: kind == S_IFDIR ? visit(child, path) : nil))
                }
                // Mappák elöl, utánuk a fájlok.
                return entries.filter { $0.children != nil } + entries.filter { $0.children == nil }
            }
            let entries = visit(web.directory, [])
            var contents = WebContents(reference: reference.relativePath, url: reference.url(in: project), manageable: web.manageable,
                                       entries: entries, omitted: omitted)
            contents.publicWeb = web.policy.guestReadable == true
            return contents
        }
    }

    /// A .web-be írható fájlnév: nem rejtett, nincs benne útvonal, nem lap és nem beállításfájl.
    static func validWebFileName(_ name: String) -> Bool {
        !name.isEmpty && name.utf8.count <= 255 && !name.hasPrefix(".") && !name.contains("/") && !name.contains("\\") &&
            !name.contains(":") && name != ".." &&
            !name.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) &&
            (name as NSString).pathExtension.lowercased() != "thnode"
    }

    /// Az azonos nevű fájlok a .web-ben (útvonal-szegmensekként), rejtett elemek és linkek nélkül; legfeljebb 8 mélységig.
    static func webFiles(named name: String, in directory: URL) -> [[String]] {
        var found: [[String]] = []
        var visited = 0
        func visit(_ url: URL, _ relative: [String]) {
            guard relative.count < 8, visited < 20_000, found.count < 20 else { return }
            for entry in ((try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? []).sorted() where !entry.hasPrefix(".") {
                visited += 1
                let child = url.appendingPathComponent(entry)
                var info = stat()
                guard lstat(child.path, &info) == 0 else { continue }
                switch info.st_mode & S_IFMT {
                case S_IFDIR: visit(child, relative + [entry])
                case S_IFREG: if entry == name { found.append(relative + [entry]) }
                default: continue
                }
            }
        }
        visit(directory, [])
        return found
    }
}
