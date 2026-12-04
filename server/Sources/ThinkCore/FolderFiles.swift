import Foundation
import Vapor

// Mappaszintű címek: a mappa fájljainak közvetlen címe (`/projekt/mappa/kep.png`) és a
// mappalista (lap nélküli mappánál magától, egyébként `?list`). A fájl a lapoktól független: akkor is elérhető, ha
// egyik lap vásznán sincs. Joga annak van, aki a projektet olvashatja (publikus projektben bárkinek); a külön publikussá
// tett fájl (`publicFiles`) belépés és jelszó nélkül is letölthető.

/// Mire mutat egy cím.
package enum FolderLocation: Sendable {
    /// Munkalap (kanonikus útvonallal).
    case sheet(WorksheetPath)
    /// Lap nélküli mappa (a mappa útvonala, feloldatlan főlappal).
    case folder(WorksheetPath)
    /// A mappa egy fájlja: a mappa útvonala és a fájl neve.
    case file(WorksheetPath, String)
}

/// A mappalista adatai.
package struct FolderListing: Sendable {
    package struct Sheet: Sendable {
        package let path: WorksheetPath
        package let worksheet: Worksheet
        package let access: DocumentAccess
        /// A lap bélyegképének változata (a fájl ideje; a kép címében: új kép után a böngésző újra kéri).
        package let thumbnail: Int
    }
    package struct File: Sendable {
        package let name: String
        package let size: Int64
        package let modified: Date?
        package let publicAccess: Bool
    }
    package let folder: WorksheetPath
    /// A mappa megjelenített neve (DocumentPolicy.title), hiányában nil (a fizikai név látszik).
    package let title: String?
    package let access: DocumentAccess
    /// A mappa lapjai (a főlap elöl), a látható (nem rejtett) lapokkal.
    package let sheets: [Sheet]
    /// Almappák neve (`.web` nélkül).
    package let folders: [String]
    /// `.web` prezentációk neve (kiterjesztés nélkül).
    package let webs: [String]
    package let files: [File]
}

/// A mappa részfája az oldaltérképhez: a mappa listája és az olvasható almappák, rekurzívan.
package struct FolderTree: Sendable {
    package let listing: FolderListing
    package let children: [FolderTree]
    /// A korlát miatt kimaradt almappák (a gyökérben összesítve: a mélyebb szintek a saját oldalukon látszanak).
    package let omitted: Int

    /// A részfa minden mappája, a gyökérrel kezdve, mélységi sorrendben.
    package var folders: [FolderListing] { [listing] + children.flatMap(\.folders) }
}

extension WorksheetStore {
    /// A mappa részfája: mappánként egy könyvtárlista, a lapok a gyorsítótárból. Korlát: legfeljebb `maxSheets` lap és
    /// `maxFolders` mappa (a szerver terhelése a részfa méretével arányos; fölötte a mélyebb mappák kimaradnak).
    /// A gyökérmappa jogosultsági hibája továbbmegy (401 / 403 / 423); a nem olvasható almappa kimarad.
    package func folderTree(_ folder: WorksheetPath, user: User?, unlocks: Set<String>, maxSheets: Int = 400, maxFolders: Int = 150) throws -> FolderTree {
        try lock.withLock { try scanning {
            var sheets = 0, folders = 0, omitted = 0
            func visit(_ path: WorksheetPath) throws -> FolderTree {
                let listing = try folderListingLocked(path, user: user, unlocks: unlocks)
                folders += 1
                sheets += listing.sheets.count
                var children: [FolderTree] = []
                for name in listing.folders {
                    guard sheets < maxSheets, folders < maxFolders else { omitted += 1; continue }
                    guard let sub = try? WorksheetPath(path.parts + [name]), let child = try? visit(sub) else { continue }
                    children.append(child)
                }
                return FolderTree(listing: listing, children: children, omitted: 0)
            }
            let tree = try visit(folder)
            return FolderTree(listing: tree.listing, children: tree.children, omitted: omitted)
        } }
    }

    /// A cím szegmenseiből: lap (almappa főlapja vagy a szülőmappa `<név>.thnode` lapja), lap nélküli mappa, vagy a
    /// szülőmappa egy fájlja. nil: nincs ilyen (vagy érvénytelen) cím.
    package func locate(_ raw: [String]) -> FolderLocation? {
        lock.withLock {
            if let path = try? WorksheetPath(raw) {
                let resolved = resolvedLocked(path)
                if let url = try? worksheetURL(resolved), isSheetFile(url) { return .sheet(resolved) }
                if let directory = try? folder(path), isPlainFolder(directory) { return .folder(path) }
            }
            guard raw.count > 1, let folder = try? WorksheetPath(Array(raw.dropLast())),
                  let name = raw.last?.precomposedStringWithCanonicalMapping,
                  (try? folderFileURL(folder, named: name)) != nil else { return nil }
            return .file(folder, name)
        }
    }

    /// A mappa közvetlenül kiszolgálható fájlja (zár alatt): látható, szabályos név, nem lapfájl és nem link.
    private func folderFileURL(_ folder: WorksheetPath, named name: String) throws -> URL {
        guard validImageStem(name), !name.hasPrefix("."), (name as NSString).pathExtension.lowercased() != "thnode" else {
            throw Abort(.notFound)
        }
        let directory = try self.folder(folder)
        guard isPlainFolder(directory) else { throw Abort(.notFound) }
        let url = directory.appendingPathComponent(name)
        try checkName(url)
        guard isSheetFile(url) else { throw Abort(.notFound) }
        return url
    }

    private func isPlainFolder(_ url: URL) -> Bool {
        guard (try? rejectLink(url)) != nil,
              let info = try? url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]) else { return false }
        return info.isDirectory == true && info.isSymbolicLink != true
    }

    /// Közvetlen fájlcím: a fájl, ha a felhasználó olvashatja (a publikus fájlt bárki).
    package func directFile(_ folder: WorksheetPath, named name: String, user: User?, unlocks: Set<String>) throws -> URL {
        try lock.withLock {
            let ctx = try context(folder)
            let url = try folderFileURL(folder, named: name)
            if isPublic(name, metadata: ctx.local) { return url }
            if try readSettings().requireLogin && user == nil { throw Abort(.unauthorized) }
            try authorize(accessLocked(ctx, user: user, unlocks: unlocks), user: user)
            return url
        }
    }

    /// A projekt tagjai: a létrehozó elöl, utána a szerkesztők (ábécérendben). Az oldaltérkép Szerkesztők szekciójához.
    package func projectMembers(_ project: String) -> [String] {
        lock.withLock {
            guard let path = try? WorksheetPath([project]), let ctx = try? context(path), let rule = ctx.rules[ctx.project] else { return [] }
            let editors = Set(rule.editors ?? []).subtracting([rule.owner].compactMap { $0 })
                .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
            return [rule.owner].compactMap { $0 } + editors
        }
    }

    /// A mappa tartalma a mappalistához (aki a projektet olvashatja).
    package func folderListing(_ folder: WorksheetPath, user: User?, unlocks: Set<String>) throws -> FolderListing {
        try lock.withLock { try scanning { try folderListingLocked(folder, user: user, unlocks: unlocks) } }
    }

    private func folderListingLocked(_ folder: WorksheetPath, user: User?, unlocks: Set<String>) throws -> FolderListing {
        if try readSettings().requireLogin && user == nil { throw Abort(.unauthorized) }
        let folder = folder.folderMain
        let ctx = try context(folder)
        let access = accessLocked(ctx, user: user, unlocks: unlocks)
        try authorize(access, user: user)
        var sheets: [FolderListing.Sheet] = []
        for name in sheetNamesLocked(folder.parts) {
            guard let path = try? namedSheetLocked(folder.parts, name), let sheetContext = try? context(path) else { continue }
            let rights = accessLocked(sheetContext, user: user, unlocks: unlocks)
            // A rejtett lap a kezelőjének is látszik (jelölve), hogy vissza tudja kapcsolni; másnak nem.
            guard rights.listed || (rights.readable && rights.manageable), let worksheet = try? read(worksheetURL(path)) else { continue }
            sheets.append(.init(path: path, worksheet: worksheet, access: rights, thumbnail: thumbnailStampLocked(path)))
        }
        sheets.sort { (a: FolderListing.Sheet, b: FolderListing.Sheet) -> Bool in
            if a.path.isMain != b.path.isMain { return a.path.isMain }
            return (a.path.sheet ?? "").localizedStandardCompare(b.path.sheet ?? "") == .orderedAscending
        }
        var folders: [String] = [], webs: [String] = [], found: [FolderListing.File] = []
        let keys: [URLResourceKey] = [.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey, .contentModificationDateKey]
        for url in try files.contentsOfDirectory(at: ctx.directory, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles]) {
            guard let info = try? url.resourceValues(forKeys: Set(keys)), info.isSymbolicLink != true else { continue }
            let name = url.lastPathComponent.precomposedStringWithCanonicalMapping
            if info.isDirectory == true {
                if url.pathExtension == "web" { webs.append(String(name.dropLast(4))) }
                else if (try? WorksheetPath(folder.parts + [name])) != nil { folders.append(name) }
            } else if info.isRegularFile == true, url.pathExtension.lowercased() != "thnode", validImageStem(name) {
                found.append(.init(name: name, size: Int64(info.fileSize ?? 0), modified: info.contentModificationDate,
                                   publicAccess: isPublic(name, metadata: ctx.local)))
            }
        }
        let order: (String, String) -> Bool = { $0.localizedStandardCompare($1) == .orderedAscending }
        return FolderListing(folder: folder, title: ctx.local.title.flatMap { $0.isEmpty ? nil : $0 }, access: access, sheets: sheets, folders: folders.sorted(by: order),
                             webs: webs.sorted(by: order), files: found.sorted { order($0.name, $1.name) })
    }
}

/// A közvetlen fájlcím válaszának típusa: a böngészőben megnyitható (kép, hang, videó, PDF, szöveg) vagy letöltendő.
/// A szöveges fájl (a HTML is) mindig `text/plain`: a ThinkNodes címén soha nem fut a fájl kódja.
package func directFileType(_ name: String) -> (mime: String, inline: Bool) {
    let ext = (name as NSString).pathExtension.lowercased()
    let media = ["png": "image/png", "jpg": "image/jpeg", "jpeg": "image/jpeg", "gif": "image/gif", "webp": "image/webp",
                 "svg": "image/svg+xml", "mp3": "audio/mpeg", "wav": "audio/wav", "ogg": "audio/ogg", "flac": "audio/flac",
                 "m4a": "audio/mp4", "aac": "audio/aac", "mp4": "video/mp4", "webm": "video/webm", "mov": "video/quicktime",
                 "pdf": "application/pdf"]
    if let mime = media[ext] { return (mime, true) }
    let text: Set<String> = ["txt", "md", "markdown", "csv", "tsv", "json", "log", "xml", "yaml", "yml", "swift", "js", "mjs",
                             "css", "html", "htm", "py", "sh", "c", "h", "cpp", "java", "kt", "rs", "go", "sql", "ini", "toml"]
    if text.contains(ext) { return ("text/plain; charset=utf-8", true) }
    return ("application/octet-stream", false)
}

// MARK: - Kezelés a mappalistából

extension WorksheetStore {
    /// Szerkesztési jog a mappára (fájlműveletek), illetve kezelési jog (mappa átnevezése, lomtárba tétele).
    func folderContextLocked(_ folder: WorksheetPath, user: User?, unlocks: Set<String>, manage: Bool) throws -> Context {
        if try readSettings().requireLogin && user == nil { throw Abort(.unauthorized) }
        let ctx = try context(folder.folderMain)
        let access = accessLocked(ctx, user: user, unlocks: unlocks)
        try authorize(access, user: user)
        guard manage ? access.manageable : access.editable else {
            throw Abort(.forbidden, reason: access.editDenial(user: user) ?? "Ehhez a művelethez a projekt kezelési joga kell (szerkesztő vagy admin).")
        }
        return ctx
    }

    /// A mappa egy fájljának átnevezése (a kiterjesztés nem változhat). A dobozok az azonosítójukkal követik
    /// (`mediaFiles`); a név szerint hivatkozó dobozokhoz a régi név azonosítóként az új névre mutat. A publikus jog marad.
    package func renameFolderFile(_ folder: WorksheetPath, from name: String, to newName: String, user: User?, unlocks: Set<String>) throws {
        try lock.withLock {
            let ctx = try folderContextLocked(folder, user: user, unlocks: unlocks, manage: false)
            let source = try folderFileURL(folder.folderMain, named: name)
            let newName = newName.precomposedStringWithCanonicalMapping.trimmingCharacters(in: .whitespaces)
            guard newName != name else { return }
            guard validImageStem(newName), !newName.hasPrefix(".") else { throw Abort(.badRequest, reason: "Érvénytelen fájlnév.") }
            guard (newName as NSString).pathExtension.lowercased() == (name as NSString).pathExtension.lowercased() else {
                throw Abort(.unprocessableEntity, reason: "A fájl kiterjesztése nem változtatható meg.")
            }
            let destination = ctx.directory.appendingPathComponent(newName)
            try rejectLink(destination)
            let caseOnly = newName.caseInsensitiveCompare(name) == .orderedSame
            if caseOnly {
                let intermediate = ctx.directory.appendingPathComponent(".rename-" + UUID().uuidString)
                try files.moveItem(at: source, to: intermediate)
                try files.moveItem(at: intermediate, to: destination)
            } else {
                _ = try unusedAttachment(newName, in: ctx.directory, metadata: nil, status: .conflict)
                try files.moveItem(at: source, to: destination)
            }
            var next = ctx
            var metadata = ctx.local
            var media = metadata.mediaFiles ?? [:]
            for (key, value) in media where value == name { media[key] = newName }
            if media[name] == nil { media[name] = newName }
            metadata.mediaFiles = media
            if var names = metadata.publicFiles, let index = names.firstIndex(of: name) {
                names[index] = newName
                metadata.publicFiles = names.sorted()
            }
            next.rules[ctx.directory] = metadata
            do { try persist(next, previous: ctx) }
            catch { try? files.moveItem(at: destination, to: source); throw error }
        }
    }

    /// A mappa egy fájlja a projekt lomtárába (az eredeti helyével). A dobozok visszavonással visszahozhatják
    /// (`archivedFiles`), ahogy a doboz menüjéből lomtárba tett fájlt.
    package func trashFolderFile(_ folder: WorksheetPath, named name: String, user: User?, unlocks: Set<String>) throws {
        try lock.withLock {
            let ctx = try folderContextLocked(folder, user: user, unlocks: unlocks, manage: false)
            let source = try folderFileURL(folder.folderMain, named: name)
            let destination = try trashDestination(source, in: ctx)
            try files.moveItem(at: source, to: destination)
            let relative = String(destination.path.dropFirst(ctx.project.path.count + "/.trash/".count))
            var next = ctx
            var metadata = ctx.local
            var archived = metadata.archivedFiles ?? [:]
            let references = (metadata.mediaFiles ?? [:]).filter { $0.value == name }.keys
            for reference in Array(references) + [name] { archived[reference] = relative }
            metadata.archivedFiles = archived
            next.rules[ctx.directory] = metadata
            do { try persist(next, previous: ctx) }
            catch { try? files.moveItem(at: destination, to: source); throw error }
        }
    }

    /// A mappa egy fájljának publikus joga (belépés nélkül is letölthető).
    package func setFolderFilePublic(_ folder: WorksheetPath, named name: String, publicAccess: Bool, user: User?, unlocks: Set<String>) throws {
        try lock.withLock {
            let ctx = try folderContextLocked(folder, user: user, unlocks: unlocks, manage: false)
            _ = try folderFileURL(folder.folderMain, named: name)
            var next = ctx
            var names = Set(ctx.local.publicFiles ?? [])
            if publicAccess { names.insert(name) } else { names.remove(name) }
            next.rules[ctx.directory]?.publicFiles = names.isEmpty ? nil : names.sorted()
            try persist(next, previous: ctx)
        }
    }

    /// Almappa (`.web` nélkül) a mappában.
    private func subfolderLocked(_ ctx: Context, _ folder: WorksheetPath, _ name: String) throws -> (url: URL, path: WorksheetPath) {
        let path = try WorksheetPath(folder.parts + [name.precomposedStringWithCanonicalMapping])
        let url = try self.folder(path)
        guard isPlainFolder(url) else { throw Abort(.notFound) }
        return (url, path)
    }

    /// A projekt beállításának laponkénti és főlap-kulcsai egy almappa áthelyezésekor (`newPrefix` nil: törlés).
    private func movePolicyKeys(_ settings: inout DocumentPolicy, from prefix: String, to newPrefix: String?) {
        func moved(_ key: String, slash: Bool) -> String?? {
            if key == prefix && !slash { return .some(newPrefix) }
            guard key.hasPrefix(prefix + "/") else { return .none }
            return .some(newPrefix.map { $0 + key.dropFirst(prefix.count) })
        }
        var pages: [String: PageSettings] = [:]
        for (key, value) in settings.worksheets ?? [:] {
            switch moved(key, slash: true) {
            case .none: pages[key] = value
            case .some(let target): if let target { pages[target] = value }
            }
        }
        var mains: [String: String] = [:]
        for (key, value) in settings.mainSheets ?? [:] {
            switch moved(key, slash: false) {
            case .none: mains[key] = value
            case .some(let target): if let target { mains[target] = value }
            }
        }
        settings.worksheets = pages.isEmpty ? nil : pages
        settings.mainSheets = mains.isEmpty ? nil : mains
    }

    /// Almappa átnevezése (`newName`: a megjelenített név; a könyvtár neve az ASCII alakja); a benne lévő lapok beállításai
    /// és főlap-jelölései az új névvel mennek tovább.
    /// A mappára mutató laplinkek nem frissülnek.
    package func renameSubfolder(_ folder: WorksheetPath, named name: String, to newName: String, user: User?, unlocks: Set<String>) throws -> WorksheetPath {
        try lock.withLock {
            let ctx = try folderContextLocked(folder, user: user, unlocks: unlocks, manage: true)
            let (source, path) = try subfolderLocked(ctx, folder.folderMain, name)
            // A megadott név a megjelenített név; a mappa fizikai neve az ASCII alakja (WorksheetPath.slug).
            let title = Self.displayName(newName)
            let slug = WorksheetPath.slug(title)
            guard !slug.isEmpty else { throw Abort(.badRequest, reason: "A névben nincs betű vagy számjegy.") }
            let renamed = try WorksheetPath(folder.folderMain.parts + [slug])
            guard renamed.url != path.url else { try writeFolderTitle(source, title); return renamed }
            let destination = try self.folder(renamed)
            let caseOnly = renamed.name.caseInsensitiveCompare(path.name) == .orderedSame
            guard caseOnly || (!files.fileExists(atPath: destination.path)
                               && !files.fileExists(atPath: destination.appendingPathExtension("thnode").path)) else {
                throw Abort(.conflict, reason: "Ilyen nevű mappa vagy munkalap már van ebben a mappában.")
            }
            let intermediate = ctx.directory.appendingPathComponent(".rename-" + UUID().uuidString)
            try files.moveItem(at: source, to: caseOnly ? intermediate : destination)
            if caseOnly { try files.moveItem(at: intermediate, to: destination) }
            var settings = ctx.rules[ctx.project]!
            movePolicyKeys(&settings, from: path.parts.dropFirst().joined(separator: "/"), to: renamed.parts.dropFirst().joined(separator: "/"))
            do { try write(settings, to: settingsURL(ctx.project)) }
            catch { try? files.moveItem(at: destination, to: source); throw error }
            try? writeFolderTitle(destination, title)
            return renamed
        }
    }

    /// Almappa a projekt lomtárába (a lapjaival és fájljaival együtt; onnan visszaállítható).
    package func trashSubfolder(_ folder: WorksheetPath, named name: String, user: User?, unlocks: Set<String>) throws {
        try lock.withLock {
            let ctx = try folderContextLocked(folder, user: user, unlocks: unlocks, manage: true)
            let (source, path) = try subfolderLocked(ctx, folder.folderMain, name)
            let destination = try trashDestination(source, in: ctx)
            try files.moveItem(at: source, to: destination)
            var settings = ctx.rules[ctx.project]!
            movePolicyKeys(&settings, from: path.parts.dropFirst().joined(separator: "/"), to: nil)
            do { try write(settings, to: settingsURL(ctx.project)) }
            catch { try? files.moveItem(at: destination, to: source); throw error }
        }
    }

    /// „Fájlok a vászonra”: a lap mappájának azon fájljai, amelyek ezen a lapon nincsenek dobozon, új dobozként a lap alá
    /// (kép és hang a saját dobozával, a többi a típusa szerint). Az azonosítókat (`mediaFiles`) elmenti; a lapot a
    /// hívó menti (közös szerkesztésen át). Visszaadja a kiegészített lapot (változatlan, ha nincs új fájl).
    package func placingFolderFiles(_ path: WorksheetPath, user: User?, unlocks: Set<String>) throws -> Worksheet {
        try lock.withLock {
            let ctx = try context(path)
            let access = accessLocked(ctx, user: user, unlocks: unlocks)
            try authorize(access, user: user)
            guard access.editable else { throw Abort(.forbidden) }
            let url = try worksheetURL(path)
            let current = try read(url)
            var media = ctx.local.mediaFiles ?? [:]
            let archived = ctx.local.archivedFiles ?? [:]
            let referenced = Set(current.nodes.compactMap { $0.file?.source == nil ? $0.file?.asset : nil }.map { media[$0] ?? $0 })
            var updated = current
            let x = current.nodes.isEmpty ? 0 : min(99_000, current.nodes.map { $0.position.x - $0.width / 2 }.min()! + 160)
            var bottom = current.nodes.map { $0.position.y + $0.height / 2 }.max() ?? -140
            for file in try attachments(at: url, named: nil, metadata: ctx.local) {
                let name = file.lastPathComponent
                let height0 = 120.0
                guard !referenced.contains(name), validImageStem(name), updated.nodes.count < 2_000, bottom + 55 + height0 <= 100_000 else { continue }
                let ext = file.pathExtension
                let lower = ext.lowercased()
                let mime = canvasMediaTypes[lower == "jpeg" ? "jpg" : lower]
                let size = try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize
                let existing = media.filter { $0.value == name }.keys.sorted().first { archived[$0] == nil }
                var canvasFile = CanvasFile(asset: existing.flatMap { canvasAssetType($0) == nil ? $0 : nil } ?? ("file-" + UUID().uuidString.lowercased()),
                                            filename: name, showFilename: true)
                var type = "document"
                var height = height0
                if let mime, let size, size <= 12 * 1024 * 1024,
                   let bytes = try? Data(contentsOf: file), matchesMediaHeader(bytes, type: mime),
                   let canonical = canvasMediaTypes.first(where: { $0.value == mime })?.key {
                    type = mime.hasPrefix("image/") ? "image" : "audio"
                    canvasFile.asset = existing.flatMap { canvasAssetType($0) == mime ? $0 : nil } ?? (UUID().uuidString.lowercased() + "." + canonical)
                    if type == "image" {
                        canvasFile.filename = file.deletingPathExtension().lastPathComponent
                        canvasFile.fileExtension = ext
                        canvasFile.showFilename = false
                    }
                    height = type == "image" ? 180 : 130
                } else if mime == nil, let size, size <= 12 * 1024 * 1024, let bytes = try? Data(contentsOf: file) {
                    type = NodeTypes.classify(filename: name, bytes: bytes)
                    if NodeTypes.root(type) == "text" { height = 220 }
                }
                let y = bottom + 55 + height / 2
                guard y + height / 2 <= 100_000 else { continue }
                bottom = y + height / 2
                updated.nodes.append(Idea(id: UUID().uuidString.lowercased(), type: type, file: canvasFile,
                                          position: Point(x: x, y: y), width: 320, height: height, fill: "@2", textColor: "@1"))
                media[canvasFile.asset] = name
            }
            guard updated.nodes != current.nodes else { return current }
            var next = ctx
            next.rules[ctx.directory]?.mediaFiles = media.isEmpty ? nil : media
            try persist(next, previous: ctx)
            return updated
        }
    }
}

// MARK: - Főoldal, laplinkek, nagy fájl

/// A mappalistába streamelve feltölthető fájl legnagyobb mérete.
package let folderUploadLimit: Int64 = 4 * 1024 * 1024 * 1024

extension WorksheetStore {
    /// A főoldalra: azok az olvasható projektek, amelyek gyökerében nincs lap (a kártyájuk a mappalistát nyitja).
    package func sheetlessProjects(user: User?, unlocks: Set<String>) -> [(path: WorksheetPath, access: DocumentAccess)] {
        lock.withLock {
            let entries = (try? files.contentsOfDirectory(at: root, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles])) ?? []
            return entries.compactMap { entry -> (WorksheetPath, DocumentAccess)? in
                guard isPlainFolder(entry), let path = try? WorksheetPath([entry.lastPathComponent.precomposedStringWithCanonicalMapping]),
                      sheetNamesLocked(path.parts).isEmpty, let ctx = try? context(path) else { return nil }
                let access = accessLocked(ctx, user: user, unlocks: unlocks)
                return access.readable || access.locked ? (path, access) : nil
            }.sorted { $0.0.name.localizedStandardCompare($1.0.name) == .orderedAscending }
        }
    }

    /// Mappa (vagy projekt) átnevezése után a projekt lapjainak azon laplinkjei, amelyek a régi helyre (vagy azon belülre)
    /// mutattak, az új helyre mutassanak: a lapok kiegészítve (nem mentve; a hívó közös szerkesztésen át menti). A
    /// relatív link relatív marad, az abszolút abszolút. `oldParts` / `newParts`: a mappa útvonala előtte és utána.
    package func folderLinkUpdates(project: String, from oldParts: [String], to newParts: [String]) -> [(path: WorksheetPath, sheet: Worksheet)] {
        lock.withLock { folderLinkUpdatesLocked(project: project, from: oldParts, to: newParts) }
    }

    func folderLinkUpdatesLocked(project: String, from oldParts: [String], to newParts: [String]) -> [(path: WorksheetPath, sheet: Worksheet)] {
        do {
            var result: [(path: WorksheetPath, sheet: Worksheet)] = []
            for path in projectSheetsLocked(project) {
                guard var sheet = try? read(worksheetURL(path)) else { continue }
                let current = path.parts
                let previous = current.starts(with: newParts) ? oldParts + current.dropFirst(newParts.count) : current
                var changed = false
                for index in sheet.nodes.indices {
                    guard let link = sheet.nodes[index].link, link.kind == .sheet, case .worksheet(let value)? = WorksheetLink(link.target) else { continue }
                    let destination = WorksheetLink.resolve(value, from: previous)
                    guard destination.starts(with: oldParts) else { continue }
                    let moved = newParts + destination.dropFirst(oldParts.count)
                    let absolute = value.hasPrefix("/") && value != "/.." && !value.hasPrefix("/../")
                    let target = absolute ? "/" + moved.joined(separator: "/") : WorksheetLink.relative(from: current, to: Array(moved))
                    guard target != value, WorksheetLink(target) != nil else { continue }
                    sheet.nodes[index].link?.target = target
                    changed = true
                }
                if changed { result.append((path, sheet)) }
            }
            return result
        }
    }

    /// A mappa beállításkulcsainak áthelyezése (a projekt beállításában) – az egyszeri névátállításhoz (Model.swift).
    func movePolicyKeysLocked(_ settings: inout DocumentPolicy, from prefix: String, to newPrefix: String) {
        movePolicyKeys(&settings, from: prefix, to: newPrefix)
    }

    /// Nagy fájl feltöltése a mappalistába, 1. lépés: jog és név ellenőrzése, ideiglenes (rejtett) fájl a mappában.
    package func beginFolderUpload(_ folder: WorksheetPath, named name: String, user: User?, unlocks: Set<String>) throws -> URL {
        try lock.withLock {
            let ctx = try folderContextLocked(folder, user: user, unlocks: unlocks, manage: false)
            try checkUploadName(name, in: ctx.directory)
            let temporary = ctx.directory.appendingPathComponent(".upload-" + UUID().uuidString)
            try rejectLink(temporary)
            guard files.createFile(atPath: temporary.path, contents: nil) else { throw Abort(.internalServerError) }
            return temporary
        }
    }

    /// 2. lépés: a megérkezett fájl ellenőrzése (ismert típusnál a fejléce) és a helyére tétele.
    package func finishFolderUpload(_ folder: WorksheetPath, temporary: URL, named name: String, user: User?, unlocks: Set<String>) throws {
        try lock.withLock {
            let ctx = try folderContextLocked(folder, user: user, unlocks: unlocks, manage: false)
            try checkUploadName(name, in: ctx.directory)
            guard temporary.deletingLastPathComponent().standardizedFileURL == ctx.directory.standardizedFileURL,
                  temporary.lastPathComponent.hasPrefix(".upload-"), isSheetFile(temporary) else { throw Abort(.badRequest) }
            let handle = try FileHandle(forReadingFrom: temporary)
            let header = (try? handle.read(upToCount: 4096)) ?? Data()
            try? handle.close()
            guard matchesUploadHeader(header, extension: (name as NSString).pathExtension.lowercased()) else {
                throw Abort(.unsupportedMediaType, reason: "A tartalom eltér a kiterjesztéstől.")
            }
            try files.moveItem(at: temporary, to: ctx.directory.appendingPathComponent(name))
        }
    }

    private func checkUploadName(_ name: String, in directory: URL) throws {
        let ext = (name as NSString).pathExtension.lowercased()
        guard validImageStem(name), !name.hasPrefix("."), canvasAssetType(name) == nil else { throw Abort(.badRequest, reason: "Érvénytelen fájlnév.") }
        guard ext != TableFiles.fileExtension else { throw Abort(.payloadTooLarge, reason: "A táblázatfájl legfeljebb 12 MiB lehet.") }
        _ = try unusedAttachment(name, in: directory, metadata: nil)
    }
}
