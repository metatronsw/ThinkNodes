import Foundation

// Régi, mappaszintű lapadatok átállítása laponkéntire (docs/files-plan.md „Laponként tárolt adatok”).
//
// Régen egy mappában egy lap volt (`X/X.thnode`), a mentett állapotai és a csevegése a mappáé volt. Most egy mappában
// több lap lehet, ezért ezek a lap nevét kapják:
//
// | Régi                     | Új                               |
// |--------------------------|----------------------------------|
// | `.version/0001_….thnode` | `.version/<lap>/0001_….thnode`   |
// | `.chat.jsonl`            | `.<lap>.chat.jsonl`              |
//
// A régi adat a mappa főlapjához kerül (régi mappában ez az egyetlen lap). Maga a lapfájl (`X/X.thnode`) és az
// előnézet (`.X.preview…`) neve nem változik. Indításkor minden projekten lefut; új elrendezésben ilyen fájl nincs,
// így a már átállított mappát érintetlenül hagyja. A lomtárból visszaállított projekt és mappa is ezen megy át.

extension WorksheetStore {
    /// Indításkor: minden projekt fáján. Az átállított mappák számát adja.
    @discardableResult
    package func migrateLegacySheets() -> Int {
        lock.withLock {
            let entries = (try? files.contentsOfDirectory(at: root, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
                                                          options: [.skipsHiddenFiles])) ?? []
            return entries.filter(isLayoutDirectory).reduce(0) { $0 + migrateLegacyFolderData($1, folder: [$1.lastPathComponent]) }
        }
    }

    /// Egy mappa és almappái (zár alatt hívandó). `folder`: a mappa útvonala a projekttel kezdve.
    @discardableResult
    func migrateLegacyFolderData(_ directory: URL, folder: [String]) -> Int {
        guard folder.count < 14, (try? rejectLink(directory)) != nil else { return 0 }
        var count = 0
        let versions = directory.appendingPathComponent(".version")
        let chat = directory.appendingPathComponent(".chat.jsonl")
        let flat = isLayoutDirectory(versions)
            ? ((try? files.contentsOfDirectory(at: versions, includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey])) ?? [])
                .filter { $0.pathExtension == "thnode" && isSheetFile($0) }
            : []
        // Több lapos mappa: az idő nélküli lapok rögzített létrehozási időt kapnak (a főlap ne változzon egy mentéstől).
        if sheetNamesLocked(folder).count > 1 { try? recordCreatedLocked(nil, folder: folder) }
        if (!flat.isEmpty || isSheetFile(chat)), let sheet = mainSheetLocked(folder) {
            count += 1
            moveIfFree(chat, to: directory.appendingPathComponent("." + sheet + ".chat.jsonl"))
            if !flat.isEmpty {
                let target = versions.appendingPathComponent(sheet)
                do {
                    if !files.fileExists(atPath: target.path) { try files.createDirectory(at: target, withIntermediateDirectories: false) }
                    for file in flat { moveIfFree(file, to: target.appendingPathComponent(file.lastPathComponent)) }
                } catch {
                    print("Sheet layout: could not create \(target.path): \(error)")
                }
            }
        }
        let entries = (try? files.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
                                                      options: [.skipsHiddenFiles])) ?? []
        for entry in entries where isLayoutDirectory(entry) && entry.pathExtension != "web" {
            count += migrateLegacyFolderData(entry, folder: folder + [entry.lastPathComponent])
        }
        return count
    }

    private func moveIfFree(_ source: URL, to destination: URL) {
        guard isSheetFile(source), !files.fileExists(atPath: destination.path) else { return }
        do { try files.moveItem(at: source, to: destination) }
        catch { print("Sheet layout: could not move \(source.path): \(error)") }
    }

    private func isLayoutDirectory(_ url: URL) -> Bool {
        guard let info = try? url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]) else { return false }
        return info.isDirectory == true && info.isSymbolicLink != true
    }
}
