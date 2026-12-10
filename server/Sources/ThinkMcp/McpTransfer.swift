import Foundation
import ThinkCore
import ThinkRender
import Vapor

// Lapok le- és feltöltése és áthelyezése projektek között (docs/mcp-kozponti-vegpont-plan.md 4.).
// - export_sheet: vázlat a válaszban (create_sheet-be visszaadható), vagy csomag (ZIP) egyszer használható letöltési címen.
// - import_sheet: csomag feltöltése egyszer használható címre; mindig új mappa, soha nem csere.
// - move_sheet / move_folder más projektbe: másolás a fájlokkal és weboldalakkal; mozgatásnál az eredeti a forrás
//   projekt lomtárába kerül (egy ember visszaállíthatja). A forrásban a rá mutató laplinkek nem követik (más projekt).
// Mentett állapot, jelszó, publikus jog, szkript-jóváhagyás soha nem megy át.
extension McpServer {
    /// A lap vázlata: a create_sheet `nodes` / `links` mezőjébe változatlanul visszaadható (helyek nélkül: az elrendezést a
    /// szerver adja), és a teljes lap olvasható szövegként. A fájl-, weboldal- és táblázatdobozok nem kerülnek bele (`skipped`).
    func outlineExport(_ sheet: Worksheet) -> [String: Any] {
        var nodes: [[String: Any]] = [], skipped: [[String: Any]] = []
        var kept = Set<String>()
        let containers = Set(sheet.nodes.compactMap(\.parent))
        for node in sheet.nodes where !node.isJunction {
            guard node.isBox || containers.contains(node.id), node.file == nil, node.link?.kind != .web, node.structure == nil else {
                skipped.append(["id": node.id, "type": node.type]); continue
            }
            var item: [String: Any] = ["id": node.id, "text": node.text]
            if let parent = node.parent { item["inside"] = parent }
            let color = Outline.colorName(node.fill)
            if !color.isEmpty { item["color"] = color }
            if node.shape != .rounded { item["shape"] = node.shape.rawValue }
            // A doboz formázása (betűméret, félkövér, nagybetűs, szövegszín, igazítás, kiemelés …) a create_sheet kulcsaival.
            // A hely és a méret nem (a szerver újra elrendezi), a laplink sem (más projektben a create_sheet elutasítaná).
            var look = BoxStyle.describe(node, project: "")
            for key in ["x", "y", "width", "height", "color", "shape", "sheet"] { look[key] = nil }
            item.merge(look) { first, _ in first }
            if let link = node.link, link.kind == .url { item["url"] = link.target }
            nodes.append(item)
            kept.insert(node.id)
        }
        // A konténerbeli doboz csak akkor marad konténerben, ha a konténer is benne van.
        for index in nodes.indices { if let inside = nodes[index]["inside"] as? String, !kept.contains(inside) { nodes[index]["inside"] = nil } }
        // Vonalak: közvetlen, és vonalcsomóponton át (A → csomópont → B egy vonal lesz A → B).
        let junctions = Set(sheet.nodes.filter(\.isJunction).map(\.id))
        var links: [[String: Any]] = []
        var seen = Set<String>()
        // A vonal megjelenése (fajta, stílus, vastagság, szín, nyíl, animáció) is átmegy; az elemre kötés és a doboz
        // pontjához kötés nem, mert a weboldal-doboz nem része a vázlatnak, és az elrendezés úgyis újra kiosztja a dobozokat.
        func add(_ from: String, _ to: String, _ label: String?, _ look: Connection) {
            guard kept.contains(from), kept.contains(to), from != to, seen.insert(from + "→" + to).inserted else { return }
            var item = LineStyle.describe(look)
            for key in ["from_element", "to_element", "from_at", "to_at"] { item[key] = nil }
            item["from"] = from
            item["to"] = to
            if let label, !label.isEmpty { item["label"] = label }
            links.append(item)
        }
        for edge in sheet.edges {
            guard let source = edge.source, let target = edge.target.node else { continue }
            if junctions.contains(target) {
                // Csomóponton át: a kimenő ág adja a nyilat és a megjelenést (azon van a nyílhegy).
                for next in sheet.edges where next.source == target { if let end = next.target.node, !junctions.contains(end) { add(source, end, edge.label ?? next.label, next) } }
            } else if !junctions.contains(source) {
                add(source, target, edge.label, edge)
            }
        }
        var result: [String: Any] = ["title": sheet.title, "nodes": nodes, "links": links, "text": sheetText(sheet).text,
                                     "note": "Pass `nodes` and `links` to create_sheet (in any project) to rebuild this sheet; the server lays it out again. Files, web pages and tables are not part of an outline: use format \"package\" or move_sheet with copy for those."]
        if let text = sheet.text, !text.isEmpty { result["description"] = text }
        if !skipped.isEmpty { result["skipped"] = skipped }
        return result
    }

    /// A lap (vagy mappa) csomagja egyszer használható letöltési címen. Mentett állapot és jelszó nincs benne; a máshonnan
    /// használt fájlok bemásolva.
    func packageExport(_ path: WorksheetPath, folder: Bool, user: User, project: String, origin: String) throws -> [String: Any] {
        let file = try store.exportPackage(path, options: PackageExportRequest(scope: folder ? "tree" : "sheet", versions: false, external: "copy"), user: user, unlocks: [])
        let registered = try store.registerExport(file, path: path, user: user)
        let ticket = runtime.issue(user: user.name, project: project, folder: path.parts, sheet: path.sheet ?? "", filename: registered.token, kind: "package")
        let address = origin + "/api/mcp-download/" + ticket
        return ["download_url": address, "method": "GET", "bytes": registered.size, "expires_in_seconds": Int(McpRuntime.uploadLifetime),
                "example": "curl -sS -o sheet.zip \"\(address)\"",
                "contains": folder ? "the folder's sheets with their sub-sheets, files and web pages" : "the sheet with its files and web pages",
                "note": "A ThinkNodes package (ZIP). Load it with import_sheet into any project you can edit. Restore points and passwords are never included."]
    }

    /// Feltöltött csomag beolvasása a célmappába, új (szabad) néven: a csomag főlapja egy új mappa főlapja lesz.
    func packageImport(_ bytes: Data, into folder: [String], name wanted: String, user: User, origin: String) throws -> [String: Any] {
        let target = try WorksheetPath(folder)
        let report = try store.uploadPackage(bytes, target: target, user: user, unlocks: [])
        guard !report.reportNeedsPassword else {
            try? store.cancelPackage(report.reportToken, user: user)
            throw OutlineError("This package is encrypted with a password; encrypted packages can only be imported by a person in the browser.")
        }
        let base = WorksheetPath.slug(wanted.isEmpty ? (report.name ?? "import") : wanted)
        let taken = Set(((try? JSONSerialization.jsonObject(with: JSONEncoder().encode(try store.browse(target, user: user, unlocks: []))) as? [String: Any])?["entries"] as? [[String: Any]] ?? [])
            .compactMap { $0["name"] as? String }.map { $0.lowercased() })
        guard let name = ([base] + (2...99).map { base + "-\($0)" }).first(where: { !taken.contains($0.lowercased()) && !$0.isEmpty }) else {
            try? store.cancelPackage(report.reportToken, user: user)
            throw OutlineError("No free name for the imported folder.")
        }
        let made = try store.commitPackage(PackageCommit(token: report.reportToken, name: name), user: user, unlocks: [])
        live.pages.publish(.structure, at: target)
        // A csomagon kívülre mutató laplinkek megmaradnak (lehet, hogy a célhelyen nem nyithatók meg).
        var external: [String] = []
        let inside = made.parts
        if let sheet = try? store.load(made, user: user, unlocks: []) {
            for node in sheet.nodes {
                guard let link = node.link, link.kind == .sheet else { continue }
                let resolved = WorksheetLink.resolve(link.target, from: made.parts)
                if !resolved.starts(with: inside) { external.append(resolved.joined(separator: "/")) }
            }
        }
        var result: [String: Any] = ["path": inside.joined(separator: "/"), "url": origin + made.address, "sheets": report.reportSheets, "files": report.reportFiles]
        if !external.isEmpty { result["external_links"] = Array(Set(external)).sorted() }
        if !report.reportWarnings.isEmpty { result["warnings"] = report.reportWarnings }
        result["note"] = "Imported as a new folder; web page scripts wait for an administrator's approval."
        return result
    }

    /// A lap másolata egy másik projekt mappájába a fájljaival (a máshonnan használtakat is bemásolva) és weboldalaival.
    /// A laplinkek abszolútak lesznek (a forrás projektjébe mutatnak); `external_links` felsorolja őket.
    func copySheet(_ path: WorksheetPath, to folder: [String], user: User) throws -> (path: WorksheetPath, report: [String: Any]) {
        let source = try store.load(path, user: user, unlocks: [])
        let project = path.parts[0]
        var sheet = source
        var external = Set<String>(), notCopied: [String] = []
        for index in sheet.nodes.indices {
            guard let link = sheet.nodes[index].link, link.kind == .sheet, case .worksheet = link.worksheetLink else { continue }
            let resolved = WorksheetLink.resolve(link.target, from: path.parts)
            sheet.nodes[index].link?.target = "/" + resolved.map(WorksheetPath.encodeSegment).joined(separator: "/")
            external.insert(resolved.joined(separator: "/"))
        }
        // A doboz fájlját és weboldalát a lap létrehozása után másoljuk (a cél lap mappájába); addig a hivatkozás kimarad.
        struct Pending { let node: String; let from: WorksheetPath; let asset: String; let name: String }
        var files: [Pending] = [], webs: [(node: String, reference: String)] = []
        for index in sheet.nodes.indices {
            let node = sheet.nodes[index]
            if let file = node.file, !file.isCommon {
                let owner = file.source.map { source in [project] + source.split(separator: "/").map(String.init) } ?? path.parts
                files.append(Pending(node: node.id, from: try WorksheetPath(owner), asset: file.asset, name: file.filename ?? file.asset))
                sheet.nodes[index].file?.source = nil
            }
            if let link = node.link, link.kind == .web { webs.append((node.id, link.target)) }
        }
        let encoded = try JSONEncoder().encode(sheet)
        let name = path.sheet ?? path.parts.last ?? "sheet"
        let made = try store.uploadSheet(encoded, named: name + ".thnode", in: folder, user: user, unlocks: [])
        var copied = try store.load(made, user: user, unlocks: [])
        var stored: [String: String] = [:]
        for item in files {
            let key = item.from.url + "|" + item.asset
            if stored[key] == nil {
                do {
                    let bytes = try store.attachmentData(item.from, named: item.asset, user: user, unlocks: [], limit: 100 * 1024 * 1024)
                    // Foglalt név a célmappában: „név-2.kit”, „név-3.kit” …
                    let stem = (item.name as NSString).deletingPathExtension, ext = (item.name as NSString).pathExtension
                    for attempt in 1...20 where stored[key] == nil {
                        let candidate = attempt == 1 ? item.name : stem + "-\(attempt)" + (ext.isEmpty ? "" : "." + ext)
                        do { stored[key] = try store.storeAttachment(bytes, named: candidate, at: made, user: user, unlocks: []) }
                        catch let error as any AbortError where error.status == .conflict { continue }
                    }
                    guard stored[key] != nil else { notCopied.append(item.name); continue }
                } catch { notCopied.append(item.name); continue }
            }
            if let index = copied.nodes.firstIndex(where: { $0.id == item.node }) { copied.nodes[index].file?.asset = stored[key]! }
        }
        var references: [String: String] = [:]
        for web in webs {
            if references[web.reference] == nil {
                guard let directory = store.webDirectory(project: project, reference: web.reference), let archive = Self.zipWeb(directory) else {
                    notCopied.append(web.reference); continue
                }
                do {
                    let info = try store.importWebArchive(archive, named: (web.reference.split(separator: "/").last.map(String.init) ?? "web").replacingOccurrences(of: ".web", with: "") + ".zip",
                                                          at: made, user: user, unlocks: [], approve: false)
                    references[web.reference] = info.reference
                } catch { notCopied.append(web.reference); continue }
            }
            if let index = copied.nodes.firstIndex(where: { $0.id == web.node }) { copied.nodes[index].link?.target = references[web.reference]! }
        }
        // Ami nem másolható (túl nagy, hiányzik), annak a doboza kimarad, hogy a lap érvényes maradjon.
        let lost = Set(webs.filter { references[$0.reference] == nil }.map(\.node) + files.filter { stored[$0.from.url + "|" + $0.asset] == nil }.map(\.node))
        if !lost.isEmpty {
            copied.nodes.removeAll { lost.contains($0.id) }
            copied.edges.removeAll { edge in edge.source.map(lost.contains) == true || edge.target.node.map(lost.contains) == true }
        }
        _ = try live.save(made, sheet: copied, user: user, client: nil, unlocks: [])
        var report: [String: Any] = ["files_copied": Set(stored.keys).count, "web_pages_copied": references.count]
        if !external.isEmpty { report["external_links"] = external.sorted() }
        if !notCopied.isEmpty { report["not_copied"] = notCopied; report["boxes_left_out"] = lost.sorted() }
        return (made, report)
    }

    /// Egy weboldal mappája ZIP-be (a rejtett fájlok és a dobozképek nélkül); nil, ha túl nagy.
    static func zipWeb(_ directory: URL) -> Data? {
        var entries: [(path: String, data: Data)] = [], total = 0
        guard let walker = FileManager.default.enumerator(at: directory, includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey]) else { return nil }
        let base = directory.standardizedFileURL.path
        for case let url as URL in walker {
            let relative = String(url.standardizedFileURL.path.dropFirst(base.count + 1))
            if relative.split(separator: "/").contains(where: { $0.hasPrefix(".") || $0 == "_kepek" }) { continue }
            guard (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true, let data = try? Data(contentsOf: url) else { continue }
            total += data.count
            guard total <= WebArchive.maximumArchive, entries.count < 5000 else { return nil }
            entries.append((relative, data))
        }
        guard entries.contains(where: { $0.path == "index.html" }) else { return nil }
        return McpZip.archive(entries)
    }

    /// A forrás projekt lapjai, amelyek erre a lapra (vagy mappára) mutatnak: áthelyezés után nem követik.
    func linksInto(_ parts: [String]) -> [String] {
        let sentinel = [parts[0], "tn-moved-" + UUID().uuidString.lowercased()]
        return store.folderLinkUpdates(project: parts[0], from: parts, to: sentinel, hosts: [])
            .map { item in (item.path.parts + [item.path.sheet].compactMap { $0 }).joined(separator: "/") }
            .filter { !$0.hasPrefix(parts.joined(separator: "/") + "/") && $0 != parts.joined(separator: "/") }
            .sorted()
    }
}
