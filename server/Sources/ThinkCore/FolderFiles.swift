import Foundation
import Vapor

// Mappaszintű címek (docs/files-plan.md 4. szakasz): a mappa fájljainak közvetlen címe (`/projekt/mappa/kep.png`) és a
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
    }
    package struct File: Sendable {
        package let name: String
        package let size: Int64
        package let modified: Date?
        package let publicAccess: Bool
    }
    package let folder: WorksheetPath
    package let access: DocumentAccess
    /// A mappa lapjai (a főlap elöl), a látható (nem rejtett) lapokkal.
    package let sheets: [Sheet]
    /// Almappák neve (`.web` nélkül).
    package let folders: [String]
    /// `.web` prezentációk neve (kiterjesztés nélkül).
    package let webs: [String]
    package let files: [File]
}

extension WorksheetStore {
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

    /// A mappa tartalma a mappalistához (aki a projektet olvashatja).
    package func folderListing(_ folder: WorksheetPath, user: User?, unlocks: Set<String>) throws -> FolderListing {
        try lock.withLock { try folderListingLocked(folder, user: user, unlocks: unlocks) }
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
            guard rights.listed, let worksheet = try? read(worksheetURL(path)) else { continue }
            sheets.append(.init(path: path, worksheet: worksheet, access: rights))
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
        return FolderListing(folder: folder, access: access, sheets: sheets, folders: folders.sorted(by: order),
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
