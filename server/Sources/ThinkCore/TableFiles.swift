import Foundation
import ThinkTable
import Vapor

// Táblázat doboz szerveroldali bekötése (docs/EXCEL.md). A táblázat logikája a ThinkTable modulban van;
// itt csak a fájlkezelés és a végpontok vannak.

package enum TableFiles {
    static let fileExtension = "table"

    static func isTable(_ name: String) -> Bool { (name as NSString).pathExtension.lowercased() == fileExtension }

    /// Mentés előtt: ellenőrzés és újraszámolás. A tárolt értéket mindig a szerver számolja (docs/EXCEL.md 3. fejezet).
    static func normalized(_ bytes: Data) throws -> Data {
        do {
            var workbook = try TableWorkbook.decode(bytes)
            TableEngine.recalculate(&workbook)
            return try workbook.encoded()
        } catch {
            throw Abort(.badRequest, reason: "A táblázat hibás vagy túl nagy.")
        }
    }

    /// Forrásfájl → munkafüzet. `split`: több munkalapos fájlból (xlsx) munkalaponként külön, egymunkalapos munkafüzet
    /// (a munkalapközi képletek helyén a tárolt érték marad, `fx`).
    static func convert(_ data: Data, filename: String, split: Bool = false) throws -> [(workbook: TableWorkbook, truncated: Bool)] {
        let ext = (filename as NSString).pathExtension.lowercased()
        let stem = (filename as NSString).deletingPathExtension
        switch ext {
        case "csv", "tsv":
            let imported = TableCSV.importCSV(data, name: stem, ext: ext)
            var workbook = TableWorkbook(imported.document)
            TableEngine.recalculate(&workbook)
            return [(workbook, imported.truncated)]
        case "xlsx":
            let archive = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-xlsx-" + UUID().uuidString + ".xlsx")
            try data.write(to: archive)
            defer { try? FileManager.default.removeItem(at: archive) }
            if !split {
                var (workbook, truncated) = try workbook(archive, name: stem)
                workbook.name = stem
                return [(workbook, truncated)]
            }
            return try sheets(archive, name: stem).map { sheet in
                var workbook = TableWorkbook(sheet.document, sheet: sheet.name)
                workbook.name = sheet.name
                return (workbook, sheet.truncated)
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

    /// A munkafüzet kicsomagolva. A ZIP a webcsomagokéval azonos ellenőrzéssel bomlik ki egy ideiglenes mappába
    /// (bejegyzések száma, kicsomagolt méret, útvonalak, szimbolikus link), a feldolgozás után a mappa törlődik.
    static func unpacked<T>(_ archive: URL, _ read: (@escaping (String) -> Data?) throws -> T) throws -> T {
        let files = FileManager.default
        let folder = files.temporaryDirectory.appendingPathComponent("thinknodes-xlsx-" + UUID().uuidString)
        defer { try? files.removeItem(at: folder) }
        do {
            try WebArchive.extractSafely(archive, into: folder, maximumEntries: 10_000, maximumExtracted: 300 * 1024 * 1024,
                                         sizeMessage: "A kicsomagolt munkafüzet legfeljebb 300 MiB lehet.")
        } catch let error as AbortError where error.status == .unprocessableEntity {
            throw Abort(.unprocessableEntity, reason: "A fájl nem olvasható Excel-munkafüzet (.xlsx).")
        }
        let root = folder.standardizedFileURL.path + "/"
        do {
            return try read { part in
                let url = folder.appendingPathComponent(part)
                return url.standardizedFileURL.path.hasPrefix(root) ? try? Data(contentsOf: url) : nil
            }
        } catch TableXLSX.Problem.notWorkbook {
            throw Abort(.unprocessableEntity, reason: "A fájl nem Excel-munkafüzet (.xlsx).")
        } catch TableXLSX.Problem.noSheets {
            throw Abort(.unprocessableEntity, reason: "A munkafüzetben nincs látható munkalap.")
        }
    }

    /// A munkafüzet egészben (munkalapközi képletekkel).
    static func workbook(_ archive: URL, name: String) throws -> (workbook: TableWorkbook, truncated: Bool) {
        try unpacked(archive) { part in try TableXLSX.workbook(name: name, part: part) }
    }

    /// A munkafüzet munkalapjai önálló táblázatként.
    static func sheets(_ archive: URL, name: String) throws -> [TableXLSX.Sheet] {
        try unpacked(archive) { part in try TableXLSX.read(name: name, part: part) }
    }

    /// A csak nézhető doboz (`xlsx` típus) tartalma: a munkafüzet `.table`-JSON-ként (a szerkesztő és a nyugalmi kép a
    /// táblázatéval azonos módon rajzolja; a munkalapok azonosítója a sorszámuk: `sh-1`, `sh-2` …). A legutóbbi
    /// munkafüzetek átalakítása a fájl útvonala, módosítási ideje és mérete szerint gyorsítótárban marad.
    package static func workbookJSON(_ file: URL) throws -> Data {
        let info = try file.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
        guard (info.fileSize ?? 0) <= workbookLimit else { throw Abort(.payloadTooLarge, reason: "A munkafüzet túl nagy (legfeljebb 12 MiB).") }
        let key = file.standardizedFileURL.path + "\u{0}" + String(info.contentModificationDate?.timeIntervalSince1970 ?? 0) + "\u{0}" + String(info.fileSize ?? 0)
        if let known = workbookCache.withLock({ cache in cache.first { $0.key == key }?.json }) { return known }
        let stem = (file.lastPathComponent as NSString).deletingPathExtension
        var (book, _) = try workbook(file, name: stem)
        for index in book.sheets.indices { book.sheets[index].id = "sh-" + String(index + 1) }
        let json = try book.encoded()
        workbookCache.withLock { cache in
            cache.removeAll { $0.key == key }
            cache.append((key, json))
            if cache.count > 8 { cache.removeFirst(cache.count - 8) }
        }
        return json
    }

    private static let workbookCache = Locked<[(key: String, json: Data)]>([])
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

extension TableFiles {
    /// Az egész munkafüzet cseréje (`scope=book`): a forrás munkalapjai név szerint (kis- és nagybetű nélkül) párosítva
    /// cserélődnek (`TableMerge`, a `mode` szerint), a párosítatlanok a végére kerülnek; a többi munkalap marad.
    static func reimportWorkbook(_ book: inout TableWorkbook, from source: TableWorkbook, mode: TableImportMode) throws {
        for index in source.sheets.indices {
            let name = source.sheets[index].name.lowercased(), incoming = source.document(index)
            if let at = book.sheets.firstIndex(where: { $0.name.lowercased() == name }) {
                book.setDocument(TableMerge.reimport(book.document(at), with: incoming, mode: mode), at: at)
            } else {
                guard book.sheets.count < TableLimits.maxSheets else { throw Abort(.payloadTooLarge, reason: "Legfeljebb \(TableLimits.maxSheets) munkalap lehet.") }
                book.append(incoming, name: source.sheets[index].name)
            }
        }
        guard book.cellCount <= TableLimits.maxBookCells else { throw Abort(.payloadTooLarge, reason: "A munkafüzet túl nagy lenne (legfeljebb \(TableLimits.maxBookCells) cella).") }
        TableEngine.recalculate(&book)
    }
}

package struct TableImportResult: Content {
    package var asset: String
    var filename: String
    package var name: String?
    var rows: Int
    var cols: Int
    var truncated: Bool
    /// A munkalapok száma.
    var sheets: Int
}

/// Végpontok (docs/EXCEL.md 7. fejezet):
/// - `POST /api/table/<lap>?from=<melléklet>`: a lap egy mellékletéből (pl. .csv) új, független táblázat.
/// - `POST /api/table/<lap>?name=<fájlnév.csv>` + törzs: feltöltött fájlból új táblázat; a feltöltött fájl nem tárolódik.
/// - `&split=1`: több munkalapos fájlból (xlsx) munkalaponként külön táblázat, a válasz ezek listája.
/// - mindkettő `&into=<meglévő .table>&sheet=<munkalap-azonosító>&mode=full|partial`: újraimportálás a meglévő táblázat
///   munkalapjába (`TableMerge`; a forrás első munkalapja). `&scope=book`: az egész munkafüzet – a forrás munkalapjai név
///   szerint párosítva cserélődnek, az újak a végére kerülnek (docs/munkalapok-plan.md 4.).
/// - `GET /api/table-export/<lap>?name=<x.table>&format=csv[&sheet=<azonosító>][&range=A1:D50]`: letöltés (értékek
///   pillanatképe, képletek nélkül; a mutatott vagy a megadott munkalap).
/// - `GET /api/table-export/<lap>?name=<x.table>&format=xlsx`: a teljes munkafüzet Excel-fájlként (munkalapok, képletek,
///   stílusok; TableExportXLSX).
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
        let split = req.query[String.self, at: "split"] == "1" && into == nil
        let sheet = req.query[String.self, at: "sheet"]
        let whole = req.query[String.self, at: "scope"] == "book" && into != nil
        let results = try await req.application.threadPool.runIfActive { () throws -> [TableImportResult] in
            let data: Data, sourceName: String
            if let from {
                data = try store.attachmentData(path, named: from, user: who.user, unlocks: who.unlocks)
                sourceName = try store.attachmentFilename(path, named: from, user: who.user, unlocks: who.unlocks)
            } else if let uploadName, let body, !body.isEmpty {
                data = body
                sourceName = (uploadName as NSString).lastPathComponent
            } else { throw Abort(.badRequest) }
            let converted = try TableFiles.convert(data, filename: sourceName, split: split || (into != nil && !whole))
            guard let (first, truncated) = converted.first else { throw Abort(.unprocessableEntity) }
            if let into {
                let filename = try store.attachmentFilename(path, named: into, user: who.user, unlocks: who.unlocks)
                guard TableFiles.isTable(filename) else { throw Abort(.badRequest, reason: "A cél csak táblázat lehet.") }
                var book = try TableWorkbook.decode(store.attachmentData(path, named: into, user: who.user, unlocks: who.unlocks))
                if whole {
                    try TableFiles.reimportWorkbook(&book, from: first, mode: mode)
                    try store.storeAttachment(book.encoded(), named: into, at: path, user: who.user, unlocks: who.unlocks, replaceText: true)
                    let largest = book.sheets.map(\.size).max { $0.rows * $0.cols < $1.rows * $1.cols } ?? TableSize(rows: 1, cols: 1)
                    return [TableImportResult(asset: into, filename: filename, name: book.name, rows: largest.rows, cols: largest.cols,
                                              truncated: truncated, sheets: book.sheets.count)]
                }
                let index = book.activeIndex(sheet)
                let merged = TableMerge.reimport(book.document(index), with: first.document(0), mode: mode)
                book.setDocument(merged, at: index)
                TableEngine.recalculate(&book)
                try store.storeAttachment(book.encoded(), named: into, at: path, user: who.user, unlocks: who.unlocks, replaceText: true)
                return [TableImportResult(asset: into, filename: filename, name: book.name, rows: merged.size.rows,
                                          cols: merged.size.cols, truncated: truncated, sheets: book.sheets.count)]
            }
            let stem = (sourceName as NSString).deletingPathExtension
            // Szétszedésnél a fájlnév a munkalap nevével bővül („Költségvetés – Január.table”).
            return try converted.map { workbook, truncated in
                let base = converted.count > 1 ? stem + " – " + TableFiles.safeName(workbook.name ?? "") : stem
                let bytes = try workbook.encoded()
                for attempt in 1...50 {
                    let filename = (attempt == 1 ? base : base + " " + String(attempt)) + "." + TableFiles.fileExtension
                    do {
                        let asset = try store.storeAttachment(bytes, named: filename, at: path, user: who.user, unlocks: who.unlocks)
                        let largest = workbook.sheets.map(\.size).max { $0.rows * $0.cols < $1.rows * $1.cols } ?? TableSize(rows: 1, cols: 1)
                        return TableImportResult(asset: asset, filename: filename, name: workbook.name, rows: largest.rows,
                                                 cols: largest.cols, truncated: truncated, sheets: workbook.sheets.count)
                    } catch let error as AbortError where error.status == .conflict { continue }
                }
                throw Abort(.conflict, reason: "Nem található szabad fájlnév a táblázatnak.")
            }
        }
        changed(path)
        return split ? try await results.encodeResponse(for: req) : try await results[0].encodeResponse(for: req)
    }

    // Letöltés: `GET /api/table-export/<lap>?name=<x.table>&format=csv[&sheet=<azonosító>]` vagy `format=xlsx`.
    app.get("api", "table-export", "**") { req async throws -> Response in
        let who = try identity(req)
        let path = try await store.sheetPath(req)
        guard let name = req.query[String.self, at: "name"] else { throw Abort(.badRequest) }
        let sheet = req.query[String.self, at: "sheet"]
        let format = req.query[String.self, at: "format"] ?? "csv"
        guard format == "csv" || format == "xlsx" else { throw Abort(.badRequest, reason: "Ismeretlen formátum.") }
        if format == "xlsx" {
            let (data, stem) = try await req.application.threadPool.runIfActive {
                guard TableFiles.isTable(try store.attachmentFilename(path, named: name, user: who.user, unlocks: who.unlocks)) else { throw Abort(.badRequest) }
                let book = try TableWorkbook.decode(store.attachmentData(path, named: name, user: who.user, unlocks: who.unlocks))
                return (TableFiles.xlsx(book), book.name)
            }
            return TableFiles.download(data, filename: (stem ?? "táblázat") + ".xlsx", fallback: "table.xlsx",
                                       type: HTTPMediaType(type: "application", subType: "vnd.openxmlformats-officedocument.spreadsheetml.sheet"))
        }
        // Választható tartomány (`range=A1:D50`); nélküle a teljes táblázat.
        let span = try req.query[String.self, at: "range"].map { text -> (rows: Range<Int>, cols: Range<Int>) in
            guard let span = TableCSV.range(text) else { throw Abort(.badRequest, reason: "Hibás tartomány.") }
            return span
        }
        let (data, stem) = try await req.application.threadPool.runIfActive {
            guard TableFiles.isTable(try store.attachmentFilename(path, named: name, user: who.user, unlocks: who.unlocks)) else { throw Abort(.badRequest) }
            let book = try TableWorkbook.decode(store.attachmentData(path, named: name, user: who.user, unlocks: who.unlocks))
            let index = book.activeIndex(sheet)
            let stem = book.sheets.count > 1 ? (book.name ?? "táblázat") + " – " + book.sheets[index].name : book.name
            return (TableCSV.export(book.document(index), rows: span?.rows, cols: span?.cols), stem)
        }
        return TableFiles.download(data, filename: (stem ?? "táblázat") + ".csv", fallback: "table.csv",
                                   type: HTTPMediaType(type: "text", subType: "csv", parameters: ["charset": "utf-8"]))
    }
}

extension TableFiles {
    /// A munkafüzet Excel-fájlként (tömörítetlen ZIP: az Excel, a Numbers és a LibreOffice is olvassa).
    package static func xlsx(_ book: TableWorkbook) -> Data {
        StoredZip.archive(TableExportXLSX.parts(book))
    }

    static func download(_ data: Data, filename: String, fallback: String, type: HTTPMediaType) -> Response {
        var headers = HTTPHeaders()
        headers.contentType = type
        let encoded = filename.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? fallback
        headers.replaceOrAdd(name: .contentDisposition, value: "attachment; filename=\"\(fallback)\"; filename*=UTF-8''" + encoded)
        return Response(status: .ok, headers: headers, body: .init(data: data))
    }
}
