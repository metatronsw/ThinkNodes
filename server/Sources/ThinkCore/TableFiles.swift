import Foundation
import ThinkTable
import Vapor

// Táblázat doboz szerveroldali bekötése (docs/EXCEL.md). A táblázat logikája a ThinkTable modulban van;
// itt csak a fájlkezelés és a végpontok vannak.

package enum TableFiles {
    static let fileExtension = "tntable"

    static func isTable(_ name: String) -> Bool { (name as NSString).pathExtension.lowercased() == fileExtension }

    /// Mentés előtt: ellenőrzés és újraszámolás. A tárolt értéket mindig a szerver számolja (docs/EXCEL.md 3. fejezet).
    static func normalized(_ bytes: Data) throws -> Data {
        do {
            var document = try TableDocument.decode(bytes)
            TableEngine.recalculate(&document)
            return try document.encoded()
        } catch {
            throw Abort(.badRequest, reason: "A táblázat hibás vagy túl nagy.")
        }
    }

    /// Forrásfájl → táblázat(ok). Több munkalapos formátumnál (második kör) munkalaponként egy.
    static func convert(_ data: Data, filename: String) throws -> [(document: TableDocument, truncated: Bool)] {
        let ext = (filename as NSString).pathExtension.lowercased()
        let stem = (filename as NSString).deletingPathExtension
        switch ext {
        case "csv", "tsv":
            let imported = TableCSV.importCSV(data, name: stem, ext: ext)
            var document = imported.document
            TableEngine.recalculate(&document)
            return [(document, imported.truncated)]
        case "xlsx":
            let archive = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-xlsx-" + UUID().uuidString + ".xlsx")
            try data.write(to: archive)
            defer { try? FileManager.default.removeItem(at: archive) }
            let sheets = try workbook(archive, name: stem)
            // Egy munkalapnál a táblázat neve a fájlé (a „Munka1” semmitmondó), többnél a munkalapé.
            return sheets.map { sheet in
                var document = sheet.document
                if sheets.count == 1 { document.name = stem }
                return (document, sheet.truncated)
            }
        default:
            throw Abort(.unsupportedMediaType, reason: "Ebből a fájltípusból még nem készíthető táblázat.")
        }
    }

    /// Munkalapnévből fájlnévrész: a fájlnévben tiltott jelek helyén szóköz, legfeljebb 60 karakter.
    static func safeName(_ name: String) -> String {
        let cleaned = String(name.unicodeScalars.map { CharacterSet.controlCharacters.contains($0) || "/\\:*?\"<>|".unicodeScalars.contains($0) ? " " : Character($0) })
            .trimmingCharacters(in: .whitespaces.union(CharacterSet(charactersIn: ".")))
        return cleaned.isEmpty ? "Munkalap" : String(cleaned.prefix(60))
    }

    // MARK: Excel-munkafüzet (docs/xlsx-import-plan.md)

    /// Csak nézhető Excel-doboz (`xlsx` típus) mérethatára: a feltöltött melléklet legfeljebb 12 MiB.
    package static let workbookLimit = 12 * 1024 * 1024

    /// A munkafüzet munkalapjai. A ZIP a webcsomagokéval azonos ellenőrzéssel bomlik ki egy ideiglenes mappába
    /// (bejegyzések száma, kicsomagolt méret, útvonalak, szimbolikus link), a feldolgozás után a mappa törlődik.
    static func workbook(_ archive: URL, name: String) throws -> [TableXLSX.Sheet] {
        let files = FileManager.default
        let folder = files.temporaryDirectory.appendingPathComponent("thinknodes-xlsx-" + UUID().uuidString)
        defer { try? files.removeItem(at: folder) }
        do {
            try WebArchive.extractSafely(archive, into: folder, maximumEntries: 10_000, maximumExtracted: 300 * 1024 * 1024,
                                         sizeMessage: "A kicsomagolt munkafüzet legfeljebb 300 MiB lehet.")
        } catch let error as AbortError where error.status == .unprocessableEntity {
            throw Abort(.unprocessableEntity, reason: "A fájl nem olvasható Excel-munkafüzet (.xlsx).")
        }
        do {
            return try TableXLSX.read(name: name) { part in
                let url = folder.appendingPathComponent(part)
                return url.standardizedFileURL.path.hasPrefix(folder.standardizedFileURL.path + "/") ? try? Data(contentsOf: url) : nil
            }
        } catch TableXLSX.Problem.notWorkbook {
            throw Abort(.unprocessableEntity, reason: "A fájl nem Excel-munkafüzet (.xlsx).")
        } catch {
            throw Abort(.unprocessableEntity, reason: "A munkafüzetben nincs látható munkalap.")
        }
    }

    /// A munkafüzet egy munkalapja a csak nézhető dobozhoz: név, méret és a táblázat-JSON.
    package struct WorkbookSheet: Sendable {
        package var name: String
        package var rows: Int
        package var cols: Int
        package var json: Data
    }

    /// A csak nézhető doboz tartalma: a munkafüzet munkalapjai táblázat-JSON-ként (a szerkesztő és a nyugalmi kép a
    /// `.tntable` fájléval azonos módon rajzolja). A legutóbbi munkafüzetek átalakítása a fájl útvonala, módosítási
    /// ideje és mérete szerint gyorsítótárban marad.
    package static func workbookSheets(_ file: URL) throws -> [WorkbookSheet] {
        let info = try file.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
        guard (info.fileSize ?? 0) <= workbookLimit else { throw Abort(.payloadTooLarge, reason: "A munkafüzet túl nagy (legfeljebb 12 MiB).") }
        let key = file.standardizedFileURL.path + "\u{0}" + String(info.contentModificationDate?.timeIntervalSince1970 ?? 0) + "\u{0}" + String(info.fileSize ?? 0)
        if let known = workbookCache.withLock({ cache in cache.first { $0.key == key }?.sheets }) { return known }
        let stem = (file.lastPathComponent as NSString).deletingPathExtension
        let sheets = try workbook(file, name: stem).map { sheet in
            WorkbookSheet(name: sheet.name, rows: sheet.document.size.rows, cols: sheet.document.size.cols, json: try sheet.document.encoded())
        }
        workbookCache.withLock { cache in
            cache.removeAll { $0.key == key }
            cache.append((key, sheets))
            if cache.count > 8 { cache.removeFirst(cache.count - 8) }
        }
        return sheets
    }

    /// A munkafüzet `sheet`. (0-tól számolt, látható) munkalapja táblázat-JSON-ként; nem létező munkalapnál nil.
    package static func sheetJSON(_ file: URL, sheet: Int) throws -> Data? {
        let sheets = try workbookSheets(file)
        return sheets.indices.contains(sheet) ? sheets[sheet].json : nil
    }

    private static let workbookCache = Locked<[(key: String, sheets: [WorkbookSheet])]>([])
}

extension WorksheetStore {

    /// A melléklet tényleges fájlneve (a név lehet azonosító is: `file-…`).
    func attachmentFilename(_ path: WorksheetPath, named name: String, user: User?, unlocks: Set<String>) throws -> String {
        guard let url = try contents(path, user: user, unlocks: unlocks, named: name).first else { throw Abort(.notFound) }
        return url.lastPathComponent
    }

    /// Melléklet tartalma olvasásra, jogosultság-ellenőrzéssel.
    package func attachmentData(_ path: WorksheetPath, named name: String, user: User?, unlocks: Set<String>, limit: Int = 12 * 1024 * 1024) throws -> Data {
        guard let url = try contents(path, user: user, unlocks: unlocks, named: name).first,
              let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize else { throw Abort(.notFound) }
        guard size <= limit else { throw Abort(.payloadTooLarge, reason: "A fájl túl nagy.") }
        return try Data(contentsOf: url)
    }
}

package struct TableImportResult: Content {
    package var asset: String
    var filename: String
    package var name: String?
    var rows: Int
    var cols: Int
    var truncated: Bool
}

/// Végpontok (docs/EXCEL.md 7. fejezet):
/// - `POST /api/table/<lap>?from=<melléklet>`: a lap egy mellékletéből (pl. .csv) új, független táblázat.
/// - `POST /api/table/<lap>?name=<fájlnév.csv>` + törzs: feltöltött fájlból új táblázat; a feltöltött fájl nem tárolódik.
/// - mindkettő `&into=<meglévő .tntable>&mode=full|partial`: újraimportálás a meglévő táblázatba (`TableMerge`).
/// - `GET /api/table-export/<lap>?name=<x.tntable>&format=csv[&range=A1:D50]`: letöltés (értékek pillanatképe, képletek nélkül).
/// A táblázat és a forrásfájl között nincs kapcsolat: a táblázat a beolvasáskori tartalom másolata.
package func registerTableRoutes(_ app: any RoutesBuilder, store: WorksheetStore,
                         identity: @escaping @Sendable (Request) throws -> (user: User?, unlocks: Set<String>),
                         verify: @escaping @Sendable (Request) throws -> Void,
                         changed: @escaping @Sendable (WorksheetPath) -> Void) {
    app.on(.POST, "api", "table", "**", body: .collect(maxSize: "12mb")) { req async throws -> Response in
        let who = try identity(req)
        try verify(req)
        let path = try await store.sheetPath(req)
        let from = req.query[String.self, at: "from"]
        let uploadName = req.query[String.self, at: "name"]
        let body = req.body.data.map { Data($0.readableBytesView) }
        let into = req.query[String.self, at: "into"]
        let mode = TableImportMode(rawValue: req.query[String.self, at: "mode"] ?? "partial") ?? .partial
        // `all=1`: több munkalapos fájlból (xlsx) munkalaponként egy táblázat, a válasz ezek listája.
        let all = req.query[String.self, at: "all"] == "1" && into == nil
        let results = try await req.application.threadPool.runIfActive { () throws -> [TableImportResult] in
            let data: Data, sourceName: String
            if let from {
                data = try store.attachmentData(path, named: from, user: who.user, unlocks: who.unlocks)
                sourceName = try store.attachmentFilename(path, named: from, user: who.user, unlocks: who.unlocks)
            } else if let uploadName, let body, !body.isEmpty {
                data = body
                sourceName = (uploadName as NSString).lastPathComponent
            } else { throw Abort(.badRequest) }
            let converted = try TableFiles.convert(data, filename: sourceName)
            guard let (document, truncated) = converted.first else { throw Abort(.unprocessableEntity) }
            if let into {
                let filename = try store.attachmentFilename(path, named: into, user: who.user, unlocks: who.unlocks)
                guard TableFiles.isTable(filename) else { throw Abort(.badRequest, reason: "A cél csak táblázat lehet.") }
                let old = try TableDocument.decode(store.attachmentData(path, named: into, user: who.user, unlocks: who.unlocks))
                let merged = TableMerge.reimport(old, with: document, mode: mode)
                try store.storeAttachment(merged.encoded(), named: into, at: path, user: who.user, unlocks: who.unlocks, replaceText: true)
                return [TableImportResult(asset: into, filename: filename, name: merged.name, rows: merged.size.rows,
                                          cols: merged.size.cols, truncated: truncated)]
            }
            let stem = (sourceName as NSString).deletingPathExtension
            // Több munkalapnál a fájlnév a munkalap nevével bővül („Költségvetés – Január.tntable”).
            return try (all ? converted : [converted[0]]).map { document, truncated in
                let base = converted.count > 1 ? stem + " – " + TableFiles.safeName(document.name ?? "") : stem
                let bytes = try document.encoded()
                for attempt in 1...50 {
                    let filename = (attempt == 1 ? base : base + " " + String(attempt)) + "." + TableFiles.fileExtension
                    do {
                        let asset = try store.storeAttachment(bytes, named: filename, at: path, user: who.user, unlocks: who.unlocks)
                        return TableImportResult(asset: asset, filename: filename, name: document.name, rows: document.size.rows,
                                                 cols: document.size.cols, truncated: truncated)
                    } catch let error as AbortError where error.status == .conflict { continue }
                }
                throw Abort(.conflict, reason: "Nem található szabad fájlnév a táblázatnak.")
            }
        }
        changed(path)
        return all ? try await results.encodeResponse(for: req) : try await results[0].encodeResponse(for: req)
    }

    // Letöltés: `GET /api/table-export/<lap>?name=<x.tntable>&format=csv` (a második körben xlsx, xls).
    app.get("api", "table-export", "**") { req async throws -> Response in
        let who = try identity(req)
        let path = try await store.sheetPath(req)
        guard let name = req.query[String.self, at: "name"] else { throw Abort(.badRequest) }
        guard (req.query[String.self, at: "format"] ?? "csv") == "csv" else { throw Abort(.badRequest, reason: "Ismeretlen formátum.") }
        // Választható tartomány (`range=A1:D50`); nélküle a teljes táblázat.
        let span = try req.query[String.self, at: "range"].map { text -> (rows: Range<Int>, cols: Range<Int>) in
            guard let span = TableCSV.range(text) else { throw Abort(.badRequest, reason: "Hibás tartomány.") }
            return span
        }
        let (data, stem) = try await req.application.threadPool.runIfActive {
            guard TableFiles.isTable(try store.attachmentFilename(path, named: name, user: who.user, unlocks: who.unlocks)) else { throw Abort(.badRequest) }
            let document = try TableDocument.decode(store.attachmentData(path, named: name, user: who.user, unlocks: who.unlocks))
            return (TableCSV.export(document, rows: span?.rows, cols: span?.cols), document.name)
        }
        let filename = (stem ?? "táblázat") + ".csv"
        var headers = HTTPHeaders()
        headers.contentType = HTTPMediaType(type: "text", subType: "csv", parameters: ["charset": "utf-8"])
        let encoded = filename.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "table.csv"
        headers.replaceOrAdd(name: .contentDisposition, value: "attachment; filename=\"table.csv\"; filename*=UTF-8''" + encoded)
        return Response(status: .ok, headers: headers, body: .init(data: data))
    }
}
