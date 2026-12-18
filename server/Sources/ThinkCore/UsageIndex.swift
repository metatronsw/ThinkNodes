import Foundation

/// Fájlok előfordulása a projekt lapjain (docs/fajl-elofordulas-plan.md, döntés: 2026-12-18): közös elemenként (fájl a
/// tulajdonos mappájában, `.web` oldal) **hány lapon** szerepel. Csak a projekten belül, a rejtett lapokkal együtt; csak a
/// lapok száma van nyilvántartva (a dobozoké nem).
///
/// Karbantartás:
/// - **mentéskor inkrementálisan** (`noteSheetSaved`): a mentett lap elemeinek halmaza cserélődik, a számok vele;
/// - **abszolút mentés**, amikor minden szerkesztő elhagyta a lapot (`usageSheetLeft`): a projekt indexe a lemezre kerül
///   (`<projekt>/.usage.json`);
/// - **felülvizsgálat**, amikor mindenki elhagyta a projektet (`usageProjectReview`): a projekt összes lapja újra bejárva,
///   az index újraépül és a lemezre kerül (közben törölt, áthelyezett lap, átnevezett fájl is helyre kerül).
/// Első kérdéskor a lemezről töltődik; ha nincs (vagy hibás), teljes bejárás készíti el.
final class UsageBook: @unchecked Sendable {
    struct Project {
        /// Lap URL-útvonala → a rajta szereplő elemek kulcsai.
        var sheets: [String: Set<String>] = [:]
        /// Lap → a dobozok nyers hivatkozásai (gyors összevetés: ha nem változtak, a mentés nem számol újra).
        var raw: [String: Set<String>] = [:]
        /// Elem kulcsa → hány lapon szerepel.
        var counts: [String: Int] = [:]
        var dirty = false

        mutating func replace(_ sheet: String, with keys: Set<String>) {
            let old = sheets[sheet] ?? []
            guard old != keys else { return }
            for key in old.subtracting(keys) {
                let next = (counts[key] ?? 1) - 1
                counts[key] = next > 0 ? next : nil
            }
            for key in keys.subtracting(old) { counts[key, default: 0] += 1 }
            sheets[sheet] = keys.isEmpty ? nil : keys
            dirty = true
        }
    }
    let lock = NSLock()
    var projects: [String: Project] = [:]
}

extension WorksheetStore {
    /// Az elem kulcsa az indexben (és a lemezen).
    static func usageKey(_ target: SharedTarget) -> String {
        switch target {
        case .file(let owner, let name): return "f:" + owner + "/" + name
        case .web(let reference): return "w:" + reference
        }
    }

    private func usageFile(_ project: String) -> URL? {
        guard let path = try? WorksheetPath([project]) else { return nil }
        return root.appendingPathComponent(path.parts[0], isDirectory: true).appendingPathComponent(".usage.json")
    }

    /// A lap dobozainak nyers hivatkozásai (fájl: forrás + azonosító, .web: cél) – a feloldás nélküli gyors összevetéshez.
    private static func rawRefs(_ board: Worksheet) -> Set<String> {
        var result = Set<String>()
        for node in board.nodes {
            if let link = node.link, link.kind == .web { result.insert("w:" + link.target) }
            else if let file = node.file, !file.isCommon { result.insert("f:" + (file.source ?? "\u{1}") + "/" + file.asset) }
        }
        return result
    }

    /// A lap elemeinek kulcsai (a tároló zárja alatt: a fájl azonosítója a tulajdonos mappa mediaFiles táblájából).
    private func usageKeysLocked(_ board: Worksheet, at sheet: WorksheetPath) -> Set<String> {
        Set(board.nodes.compactMap { node in
            if let file = node.file, file.isCommon { return nil }
            return targetLocked(of: node, at: sheet).map(Self.usageKey)
        })
    }

    /// A projekt teljes bejárása (a zár alatt): minden lap (a rejtettek is) elemei.
    private func usageScanLocked(_ project: String) -> UsageBook.Project {
        scanning {
            var result = UsageBook.Project()
            for sheet in projectSheetsLocked(project) {
                guard let board = try? read(worksheetURL(sheet)) else { continue }
                result.raw[sheet.url] = Self.rawRefs(board)
                result.replace(sheet.url, with: usageKeysLocked(board, at: sheet))
            }
            return result
        }
    }

    /// A projekt indexe: a memóriából, különben a lemezről, különben teljes bejárással (és mentéssel).
    private func usageProject(_ project: String) -> UsageBook.Project {
        if let known = usageBook.lock.withLock({ usageBook.projects[project] }) { return known }
        var loaded: UsageBook.Project?
        if let url = usageFile(project), let data = try? Data(contentsOf: url),
           let stored = try? JSONDecoder().decode(UsageBook.StoredIndex.self, from: data), stored.version == 1 {
            var project = UsageBook.Project()
            for (sheet, keys) in stored.sheets { project.replace(sheet, with: Set(keys)) }
            project.dirty = false
            loaded = project
        }
        let fresh = loaded == nil
        let built = loaded ?? lock.withLock { usageScanLocked(project) }
        let result = usageBook.lock.withLock { () -> UsageBook.Project in
            if let raced = usageBook.projects[project] { return raced }
            usageBook.projects[project] = built
            return built
        }
        if fresh { saveUsage(project) }
        return result
    }

    /// Mentés után (a tároló zárján kívül): a lap elemei frissülnek az indexben (inkrementálisan).
    package func noteSheetSaved(_ path: WorksheetPath, _ board: Worksheet) {
        let project = path.parts[0], raw = Self.rawRefs(board)
        // Csak betöltött projektnél (különben a betöltés / bejárás úgyis a mostani állapotot látja; a lemezről betöltött
        // index ezt a mentést a lap elhagyásakor vagy a felülvizsgálatkor kapja meg).
        guard usageBook.lock.withLock({ usageBook.projects[project] != nil }) else { return }
        // A lap kulcsa a feloldott alak (a főlap a nevével), mint a bejárásban (projectSheetsLocked).
        let sheet = lock.keepingLive { resolvedLocked(path) }
        guard usageBook.lock.withLock({ usageBook.projects[project]?.raw[sheet.url] != raw }) else { return }
        let keys = lock.keepingLive { usageKeysLocked(board, at: sheet) }
        usageBook.lock.withLock {
            usageBook.projects[project]?.raw[sheet.url] = raw
            usageBook.projects[project]?.replace(sheet.url, with: keys)
        }
    }

    /// Abszolút mentés: minden szerkesztő elhagyta a lapot (`key`: a lap URL-útvonala) – a projekt indexe a lemezre kerül.
    package func usageSheetLeft(_ key: String) {
        // A lap mentései már bekerültek (noteSheetSaved); itt a projekt indexe a lemezre íródik.
        guard let project = key.split(separator: "/").first.map({ String($0).removingPercentEncoding ?? String($0) }) else { return }
        saveUsage(project)
    }

    /// Felülvizsgálat: mindenki elhagyta a projektet – teljes bejárás, az index újraépül és a lemezre kerül.
    package func usageProjectReview(_ project: String) {
        guard (try? WorksheetPath([project])) != nil else { return }
        let built = lock.withLock { usageScanLocked(project) }
        usageBook.lock.withLock { usageBook.projects[project] = built }
        saveUsage(project, force: true)
    }

    /// A projekt indexe a lemezre (ha változott; `force`: mindenképp).
    private func saveUsage(_ project: String, force: Bool = false) {
        let snapshot = usageBook.lock.withLock { () -> UsageBook.Project? in
            guard let known = usageBook.projects[project], force || known.dirty || usageFile(project).map({ !files.fileExists(atPath: $0.path) }) == true else { return nil }
            usageBook.projects[project]?.dirty = false
            return known
        }
        guard let snapshot, let url = usageFile(project) else { return }
        let stored = UsageBook.StoredIndex(version: 1, sheets: snapshot.sheets.mapValues { $0.sorted() })
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        if let data = try? encoder.encode(stored) { try? data.write(to: url, options: .atomic) }
    }

    /// Hány lapon szerepel a mappa (`folder`) egy-egy fájlja és .web oldala; `except`: ez a lap nem számít (a kliens
    /// élőben számolja a sajátját). Kulcs: a bejegyzés neve; 0 lapnál is szerepel.
    package func sheetCounts(in folder: WorksheetPath, entries: [(name: String, web: Bool)], except: String?) -> [String: Int] {
        let project = folder.parts[0]
        let index = usageProject(project)
        let excluded = except.flatMap { sheet in index.sheets[sheet] } ?? []
        var result: [String: Int] = [:]
        for entry in entries {
            let key: String
            if entry.web {
                let inProject = folder.parts.dropFirst().joined(separator: "/")
                key = Self.usageKey(.web(reference: (inProject.isEmpty ? "" : inProject + "/") + entry.name))
            } else {
                key = Self.usageKey(.file(owner: folder.folderURL, name: entry.name))
            }
            result[entry.name] = (index.counts[key] ?? 0) - (excluded.contains(key) ? 1 : 0)
        }
        return result
    }
}

extension UsageBook {
    struct StoredIndex: Codable {
        let version: Int
        let sheets: [String: [String]]
    }
}
