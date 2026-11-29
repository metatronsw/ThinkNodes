import Foundation
import Testing
import Vapor
@testable import ThinkCore

// Több lap egy mappában (docs/files-plan.md): címzés, a régi `X/X.thnode` átállítása, laponkénti verzió és csevegés.

private func makeStore() throws -> (WorksheetStore, URL) {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-layout-\(UUID())")
    let store = try WorksheetStore(root: root)
    try store.setUser(name: "admin", role: .admin, passwordHash: "unused")
    return (store, store.dataRoot)
}

private let admin = User(name: "admin", role: .admin, passwordHash: "")

private func write(_ text: String, _ url: URL) throws {
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data(text.utf8).write(to: url)
}

@Test func worksheetPathSeparatesFolderAndSheet() throws {
    let main = try WorksheetPath(["proj", "al"])
    #expect(main.isMain && main.sheet == "index" && main.name == "al" && main.url == "proj/al")
    let other = try WorksheetPath(folder: ["proj", "al"], sheet: "Másik")
    #expect(!other.isMain && other.name == "Másik" && other.url == "proj/al/M%C3%A1sik" && other.folderURL == "proj/al")
    #expect(other.folderMain.url == "proj/al")
    // A projekt gyökerében `log` nevű lap sem lehet (a Log címe), és a lapnév is csak érvényes szegmens.
    #expect(throws: Abort.self) { try WorksheetPath(folder: ["proj"], sheet: "log") }
    #expect(throws: Abort.self) { try WorksheetPath(folder: ["proj"], sheet: "a.b") }
    #expect(throws: Abort.self) { try WorksheetPath(folder: Array(repeating: "m", count: 12), sheet: "lap") }
}

@Test func folderResolvesToIndexThenFirstVisibleSheet() throws {
    let (store, root) = try makeStore()
    defer { try? FileManager.default.removeItem(at: root) }
    let project = try WorksheetPath(["proj"])
    _ = try store.open(project, user: admin)
    _ = try store.open(try WorksheetPath(["proj", "Aaa"]), user: admin)
    #expect(FileManager.default.fileExists(atPath: root.appendingPathComponent("proj/index.thnode").path))
    let folder = root.appendingPathComponent("proj")
    for name in ["Bbb", "Ccc"] {
        try write(#"{"schemaVersion":\#(Worksheet.currentSchema),"title":"\#(name)","nodes":[],"edges":[]}"#, folder.appendingPathComponent(name + ".thnode"))
    }

    // Az almappa erősebb, mint az azonos nevű lap; egyébként a szülőmappa lapja.
    #expect(try store.sheetPath(["proj"]).url == "proj")
    #expect(try store.sheetPath(["proj", "Aaa"]).url == "proj/Aaa")
    let bbb = try store.sheetPath(["proj", "Bbb"])
    #expect(bbb.parts == ["proj"] && bbb.sheet == "Bbb" && bbb.url == "proj/Bbb")
    #expect(try store.load(bbb, user: admin).title == "Bbb")
    #expect(try store.sheetPath(url: "proj/Ccc").sheet == "Ccc")
    // Kifejezett `index`: a főlap, a kanonikus címe a mappáé.
    #expect(try store.sheetPath(["proj", "index"]).url == "proj")
    // Nem létező cél: a mappa főlapja marad (a hívó 404-et ad).
    #expect(try store.sheetPath(["proj", "Nincs"]).url == "proj/Nincs")
    #expect(!store.pageExists(try store.sheetPath(["proj", "Nincs"])))

    // Főlap nélkül: ábécérendben az első nem rejtett lap.
    _ = try store.manage(bbb, operation: DocumentAction(scope: "sheet", action: "hide"), user: admin, unlocks: [])
    try FileManager.default.moveItem(at: folder.appendingPathComponent("index.thnode"), to: folder.appendingPathComponent("Aaa-regi.thnode"))
    #expect(try store.sheetPath(["proj"]).url == "proj/Aaa-regi")
    try FileManager.default.moveItem(at: folder.appendingPathComponent("Aaa-regi.thnode"), to: folder.appendingPathComponent("Zzz.thnode"))
    #expect(try store.sheetPath(["proj"]).url == "proj/Ccc")
}

@Test func versionsAndChatAreKeptPerSheet() throws {
    let (store, root) = try makeStore()
    defer { try? FileManager.default.removeItem(at: root) }
    let project = try WorksheetPath(["proj"])
    _ = try store.open(project, user: admin)
    try write(#"{"schemaVersion":\#(Worksheet.currentSchema),"title":"Másik","nodes":[],"edges":[]}"#, root.appendingPathComponent("proj/Masik.thnode"))
    let other = try store.sheetPath(["proj", "Masik"])
    _ = try store.saveVersion(project, user: admin, unlocks: [])
    _ = try store.saveVersion(other, user: admin, unlocks: [])
    _ = try store.saveVersion(other, user: admin, unlocks: [])
    #expect(try store.versions(project, user: admin, unlocks: []).versions.count == 1)
    #expect(try store.versions(other, user: admin, unlocks: []).versions.count == 2)
    #expect(try store.version(other, number: 2, user: admin, unlocks: []).title == "Másik")
    _ = try store.postChat(other, text: "Szia", user: admin)
    #expect(try store.chat(project, user: admin).isEmpty)
    #expect(try store.chat(other, user: admin).map(\.text) == ["Szia"])
    let folder = root.appendingPathComponent("proj")
    #expect(FileManager.default.fileExists(atPath: folder.appendingPathComponent(".Masik.chat.jsonl").path))
    #expect(try FileManager.default.contentsOfDirectory(atPath: folder.appendingPathComponent(".version").path).sorted() == ["Masik", "index"])
}

@Test func legacyLayoutMovesToIndexOnce() throws {
    let (store, root) = try makeStore()
    defer { try? FileManager.default.removeItem(at: root) }
    let project = root.appendingPathComponent("regi")
    let sheet = #"{"schemaVersion":\#(Worksheet.currentSchema),"title":"Régi","nodes":[],"edges":[]}"#
    try write(#"{"owner":"admin","guestReadable":false,"worksheets":{"regi.thnode":{"hidden":false,"frozen":true},"al/al.thnode":{"hidden":true},"al/más.thnode":{"hidden":true}}}"#,
              project.appendingPathComponent(".settings.json"))
    try write(sheet, project.appendingPathComponent("regi.thnode"))
    try write("<svg/>", project.appendingPathComponent(".regi.preview.svg"))
    try write(sheet, project.appendingPathComponent(".version/0001_20261123-142530.thnode"))
    try write(#"{"id":"m1","author":"admin","time":"2026-11-23T14:25:30Z","text":"Régi üzenet"}"# + "\n", project.appendingPathComponent(".chat.jsonl"))
    try write("{}", project.appendingPathComponent("al/.settings.json"))
    try write(sheet, project.appendingPathComponent("al/al.thnode"))
    try write("jegyzet", project.appendingPathComponent("al/jegyzet.txt"))
    // Már átállított mappa: érintetlen marad.
    try write("{}", project.appendingPathComponent("uj/.settings.json"))
    try write(sheet, project.appendingPathComponent("uj/index.thnode"))

    #expect(store.migrateLegacySheets() == 2)
    let files = FileManager.default
    for path in ["regi/index.thnode", "regi/.index.preview.svg", "regi/.version/index/0001_20261123-142530.thnode",
                 "regi/.index.chat.jsonl", "regi/al/index.thnode", "regi/al/jegyzet.txt", "regi/uj/index.thnode"] {
        #expect(files.fileExists(atPath: root.appendingPathComponent(path).path), "\(path)")
    }
    for path in ["regi/regi.thnode", "regi/.regi.preview.svg", "regi/.chat.jsonl", "regi/al/al.thnode"] {
        #expect(!files.fileExists(atPath: root.appendingPathComponent(path).path), "\(path)")
    }
    let settings = try String(contentsOf: project.appendingPathComponent(".settings.json"), encoding: .utf8)
    #expect(settings.contains("\"index.thnode\"") && settings.contains("\"al/index.thnode\"") && settings.contains("\"al/más.thnode\""))
    #expect(!settings.contains("\"regi.thnode\"") && !settings.contains("\"al/al.thnode\""))

    // A laponkénti beállítás az új kulccsal él: a főlap zárolt, az allap rejtett.
    let main = try WorksheetPath(["regi"])
    #expect(try store.access(main, sheet: store.load(main, user: admin), user: admin).frozen)
    #expect(try store.list(user: admin, childrenOf: main).map(\.path.url) == ["regi/uj"])
    #expect(try store.versions(main, user: admin, unlocks: []).versions.count == 1)
    #expect(try store.chat(main, user: admin).map(\.text) == ["Régi üzenet"])
    #expect(store.migrateLegacySheets() == 0)
}
