import Foundation

// Régi lapelrendezés átállítása (docs/files-plan.md „Laponként tárolt adatok”).
//
// Régen egy mappában egy lap volt, a mappával azonos nevű `X/X.thnode`; most a mappa főlapja `X/index.thnode`, és
// mellette más lapok is lehetnek. Az átállítás a mappa főlapjával együtt a hozzá tartozó adatokat is viszi:
//
// | Régi                         | Új                                  |
// |------------------------------|-------------------------------------|
// | `X/X.thnode`                 | `X/index.thnode`                    |
// | `.X.preview[-dark].svg/webp` | `.index.preview[-dark].svg/webp`    |
// | `.version/0001_….thnode`     | `.version/index/0001_….thnode`      |
// | `.chat.jsonl`                | `.index.chat.jsonl`                 |
// | `worksheets["al/al.thnode"]` | `worksheets["al/index.thnode"]`     |
//
// Indításkor minden projekten lefut; a már átállított mappát érintetlenül hagyja. A lomtárból visszaállított projekt
// és mappa, valamint a régi formájú csomag (ZIP) ugyanezen megy át.

extension WorksheetStore {
    private static let previewSuffixes = [".preview.svg", ".preview-dark.svg", ".preview.webp", ".preview-dark.webp"]

    /// Indításkor: minden projekt fáján. Az átállított mappák számát adja.
    @discardableResult
    package func migrateLegacySheets() -> Int {
        lock.withLock {
            let entries = (try? files.contentsOfDirectory(at: root, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
                                                          options: [.skipsHiddenFiles])) ?? []
            return entries.filter(isLayoutDirectory).reduce(0) { $0 + migrateLegacyProjectLocked($1) }
        }
    }

    /// Egy projekt (vagy kicsomagolt csomag) gyökere: a mappafa átállítása és a gyökér `.settings.json` laponkénti
    /// beállításainak kulcsai. `name`: a gyökérlap régi neve, ha eltér a mappa nevétől (pl. lomtárbeli `UUID-név`).
    @discardableResult
    func migrateLegacyProjectLocked(_ project: URL, name: String? = nil) -> Int {
        var renamed: [[String]] = []
        migrateLegacyTree(project, name: name ?? project.lastPathComponent, relative: [], renamed: &renamed)
        guard !renamed.isEmpty, let url = try? settingsURL(project), files.fileExists(atPath: url.path),
              var policy = try? readPolicy(url), let pages = policy.worksheets else { return renamed.count }
        var keys: [String: String] = [:]
        for relative in renamed {
            let legacyName = relative.last ?? (name ?? project.lastPathComponent)
            let old = (relative + [legacyName + ".thnode"]).joined(separator: "/").precomposedStringWithCanonicalMapping
            keys[old] = (relative + [WorksheetPath.main + ".thnode"]).joined(separator: "/").precomposedStringWithCanonicalMapping
        }
        var next: [String: PageSettings] = [:]
        for (key, value) in pages {
            let normalized = key.precomposedStringWithCanonicalMapping
            next[keys[normalized] ?? key] = value
        }
        if next != pages {
            policy.worksheets = next
            try? write(policy, to: url)
        }
        return renamed.count
    }

    /// Egy mappa és almappái. `renamed`: azok a (gyökérhez viszonyított) mappák, ahol a főlap átnevezése megtörtént.
    func migrateLegacyTree(_ directory: URL, name: String, relative: [String], renamed: inout [[String]]) {
        guard relative.count < 14, (try? rejectLink(directory)) != nil else { return }
        let main = directory.appendingPathComponent(WorksheetPath.main + ".thnode")
        let legacy = directory.appendingPathComponent(name + ".thnode")
        if name != WorksheetPath.main, isLayoutFile(legacy), !files.fileExists(atPath: main.path) {
            do {
                try files.moveItem(at: legacy, to: main)
                renamed.append(relative)
                for suffix in Self.previewSuffixes {
                    moveIfFree(directory.appendingPathComponent("." + name + suffix),
                               to: directory.appendingPathComponent("." + WorksheetPath.main + suffix))
                }
            } catch {
                print("Sheet layout: could not rename \(legacy.path): \(error)")
            }
        }
        if isLayoutFile(main) { migrateLegacySheetData(directory) }
        let entries = (try? files.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
                                                      options: [.skipsHiddenFiles])) ?? []
        for entry in entries where isLayoutDirectory(entry) && entry.pathExtension != "web" {
            migrateLegacyTree(entry, name: entry.lastPathComponent, relative: relative + [entry.lastPathComponent], renamed: &renamed)
        }
    }

    /// A főlap régi, mappaszintű adatai a főlap nevére: a `.version` közvetlen fájljai a `.version/index` alá, a
    /// `.chat.jsonl` a `.index.chat.jsonl` helyére. Új elrendezésben ilyen fájl nincs, így többször is futhat.
    private func migrateLegacySheetData(_ directory: URL) {
        moveIfFree(directory.appendingPathComponent(".chat.jsonl"),
                   to: directory.appendingPathComponent("." + WorksheetPath.main + ".chat.jsonl"))
        let versions = directory.appendingPathComponent(".version")
        guard isLayoutDirectory(versions) else { return }
        let flat = ((try? files.contentsOfDirectory(at: versions, includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey])) ?? [])
            .filter { $0.pathExtension == "thnode" && isLayoutFile($0) }
        guard !flat.isEmpty else { return }
        let target = versions.appendingPathComponent(WorksheetPath.main)
        do {
            if !files.fileExists(atPath: target.path) { try files.createDirectory(at: target, withIntermediateDirectories: false) }
        } catch {
            print("Sheet layout: could not create \(target.path): \(error)")
            return
        }
        for file in flat { moveIfFree(file, to: target.appendingPathComponent(file.lastPathComponent)) }
    }

    private func moveIfFree(_ source: URL, to destination: URL) {
        guard isLayoutFile(source), !files.fileExists(atPath: destination.path) else { return }
        do { try files.moveItem(at: source, to: destination) }
        catch { print("Sheet layout: could not move \(source.path): \(error)") }
    }

    private func isLayoutDirectory(_ url: URL) -> Bool {
        guard let info = try? url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]) else { return false }
        return info.isDirectory == true && info.isSymbolicLink != true
    }

    private func isLayoutFile(_ url: URL) -> Bool {
        guard let info = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]) else { return false }
        return info.isRegularFile == true && info.isSymbolicLink != true
    }
}
