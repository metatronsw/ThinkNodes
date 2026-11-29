import Foundation
import Testing
import Vapor
@testable import ThinkCore

// Több lap egy mappában (docs/files-plan.md): címzés, főlap (projektbeállítás, különben a legrégebbi lap), lap
// átnevezése és törlése a mappa nélkül, laponkénti verzió és csevegés, a régi mappaszintű adatok átállítása.

private func makeStore() throws -> (WorksheetStore, URL) {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-layout-\(UUID())")
    let store = try WorksheetStore(root: root)
    try store.setUser(name: "admin", role: .admin, passwordHash: "unused")
    return (store, store.dataRoot)
}

private let admin = User(name: "admin", role: .admin, passwordHash: "")
private let emptySheet = #"{"schemaVersion":\#(Worksheet.currentSchema),"title":"Lap","nodes":[],"edges":[]}"#

private func write(_ text: String, _ url: URL) throws {
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data(text.utf8).write(to: url)
}

private func manage(_ store: WorksheetStore, _ path: WorksheetPath, _ action: String, _ value: String? = nil, scope: String = "sheet") throws -> WorksheetPath? {
    try store.manage(path, operation: DocumentAction(scope: scope, action: action, value: value), user: admin, unlocks: [])
}

private func newSheet(_ store: WorksheetStore, _ folder: [String], _ name: String) throws -> WorksheetPath {
    _ = try store.open(WorksheetPath(folder: folder, sheet: name, main: false), user: admin, createOnly: true)
    return try store.sheetPath(folder + [name])
}

@Test func worksheetPathSeparatesFolderAndSheet() throws {
    let main = try WorksheetPath(["proj", "al"])
    #expect(main.isMain && main.sheet == nil && main.name == "al" && main.url == "proj/al")
    let other = try WorksheetPath(folder: ["proj", "al"], sheet: "Másik", main: false)
    #expect(!other.isMain && other.name == "Másik" && other.url == "proj/al/M%C3%A1sik" && other.folderURL == "proj/al")
    #expect(other.folderMain.url == "proj/al" && other.folderMain.sheet == nil)
    #expect(try WorksheetPath(folder: ["proj", "al"], sheet: "Terv", main: true).url == "proj/al")
    // A projekt gyökerében `log` nevű (nem fő)lap nem lehet (a Log címe), és a lapnév is csak érvényes szegmens.
    #expect(throws: Abort.self) { try WorksheetPath(folder: ["proj"], sheet: "log", main: false) }
    #expect(throws: Abort.self) { try WorksheetPath(folder: ["proj"], sheet: "a.b", main: false) }
    #expect(throws: Abort.self) { try WorksheetPath(folder: Array(repeating: "m", count: 12), sheet: "lap", main: false) }
}

@Test func mainSheetFollowsProjectSettingThenOldest() throws {
    let (store, root) = try makeStore()
    defer { try? FileManager.default.removeItem(at: root) }
    let folder = root.appendingPathComponent("proj")
    _ = try store.open(try WorksheetPath(["proj"]), user: admin)
    #expect(FileManager.default.fileExists(atPath: folder.appendingPathComponent("proj.thnode").path))
    let second = try newSheet(store, ["proj"], "Bbb")
    #expect(second.url == "proj/Bbb" && !second.isMain)
    #expect(throws: Abort.self) { try newSheet(store, ["proj"], "Bbb") }

    // Főlap-beállítás nélkül a legrégebbi lap a főlap.
    let first = try store.sheetPath(["proj"])
    #expect(first.sheet == "proj" && first.isMain && first.url == "proj")
    #expect(try store.sheetPath(["proj", "proj"]).url == "proj")
    // Kézzel bemásolt lap (létrehozási idő nélkül): a fájl ideje számít, nem lesz tőle főlap.
    try write(emptySheet, folder.appendingPathComponent("Aaa.thnode"))
    #expect(try store.sheetPath(["proj"]).sheet == "proj")

    // Főlap beállítása: a projekt beállításában; a lap címe a mappa címe lesz, a régi főlapé `mappa/név`.
    #expect(try manage(store, second, "main")?.url == "proj")
    #expect(try store.sheetPath(["proj"]).sheet == "Bbb")
    #expect(try store.sheetPath(["proj", "proj"]).url == "proj/proj")
    let settings = try String(contentsOf: folder.appendingPathComponent(".settings.json"), encoding: .utf8)
    #expect(settings.contains("\"mainSheets\"") && settings.contains("\"Bbb\""))

    // A főlap átnevezése a mappát nem érinti, és főlap marad.
    let renamed = try #require(try manage(store, try store.sheetPath(["proj"]), "rename", "Kezdo"))
    #expect(renamed.url == "proj" && renamed.sheet == "Kezdo")
    #expect(FileManager.default.fileExists(atPath: folder.appendingPathComponent("Kezdo.thnode").path))
    #expect(!FileManager.default.fileExists(atPath: folder.appendingPathComponent("Bbb.thnode").path))
    #expect(try store.load(renamed, user: admin).title == "Bbb")
    // Ütköző név: másik lap vagy almappa.
    #expect(throws: Abort.self) { try manage(store, renamed, "rename", "proj") }
    _ = try store.open(try WorksheetPath(["proj", "al"]), user: admin)
    #expect(throws: Abort.self) { try manage(store, renamed, "rename", "al") }

    // A főlap törlése: a jelölés megszűnik, a legrégebbi lap lesz a főlap.
    #expect(try manage(store, renamed, "delete") == nil)
    #expect(try store.sheetPath(["proj"]).sheet == "proj")
    #expect(!(try String(contentsOf: folder.appendingPathComponent(".settings.json"), encoding: .utf8)).contains("\"mainSheets\""))
    // Rejtett lap nem lesz magától főlap.
    _ = try manage(store, try store.sheetPath(["proj"]), "hide")
    #expect(try store.sheetPath(["proj"]).sheet == "Aaa")
}

@Test func listShowsSiblingsAndSubfolderMains() throws {
    let (store, root) = try makeStore()
    defer { try? FileManager.default.removeItem(at: root) }
    let project = try WorksheetPath(["proj"])
    _ = try store.open(project, user: admin)
    _ = try newSheet(store, ["proj"], "Masik")
    _ = try store.open(try WorksheetPath(["proj", "al"]), user: admin)
    _ = try newSheet(store, ["proj", "al"], "Belso")
    // Kézzel bemásolt mappa beállításfájl nélkül: a projekt jogait örökli.
    try write(emptySheet, root.appendingPathComponent("proj/kezi/kezi.thnode"))
    try write("adat", root.appendingPathComponent("proj/csakfajl/adat.txt"))
    let main = try store.sheetPath(["proj"])
    #expect(try store.list(user: admin, childrenOf: main).map(\.path.url) == ["proj/Masik", "proj/al", "proj/kezi"])
    #expect(try store.list(user: admin, childrenOf: main, recursive: true).map(\.path.url) == ["proj/Masik", "proj/al", "proj/al/Belso", "proj/kezi"])
    #expect(try store.list(user: admin, childrenOf: store.sheetPath(["proj", "Masik"])).map(\.path.url) == ["proj", "proj/al", "proj/kezi"])
    #expect(try store.list(user: admin, rootsOnly: true).map(\.path.url) == ["proj"])
    #expect(try store.load(try store.sheetPath(["proj", "kezi"]), user: admin).title == "Lap")
}

@Test func versionsChatAndPreviewFollowTheSheet() throws {
    let (store, root) = try makeStore()
    defer { try? FileManager.default.removeItem(at: root) }
    _ = try store.open(try WorksheetPath(["proj"]), user: admin)
    let main = try store.sheetPath(["proj"])
    let other = try newSheet(store, ["proj"], "Masik")
    _ = try store.saveVersion(main, user: admin, unlocks: [])
    _ = try store.saveVersion(other, user: admin, unlocks: [])
    _ = try store.saveVersion(other, user: admin, unlocks: [])
    _ = try store.postChat(other, text: "Szia", user: admin)
    _ = try store.preview(other, user: admin)
    #expect(try store.versions(main, user: admin, unlocks: []).versions.count == 1)
    #expect(try store.versions(other, user: admin, unlocks: []).versions.count == 2)
    #expect(try store.chat(main, user: admin).isEmpty)
    let folder = root.appendingPathComponent("proj")
    let files = FileManager.default
    for path in [".Masik.chat.jsonl", ".Masik.preview.svg", ".version/Masik", ".version/proj"] {
        #expect(files.fileExists(atPath: folder.appendingPathComponent(path).path), "\(path)")
    }

    // Átnevezéskor a kísérő fájlok az új nevet kapják.
    let renamed = try #require(try manage(store, other, "rename", "Uj"))
    #expect(renamed.url == "proj/Uj")
    #expect(try store.versions(renamed, user: admin, unlocks: []).versions.count == 2)
    #expect(try store.chat(renamed, user: admin).map(\.text) == ["Szia"])
    #expect(!files.fileExists(atPath: folder.appendingPathComponent(".Masik.chat.jsonl").path))

    // Lomtárba a kísérő fájlokkal együtt, visszaállításkor velük jön vissza.
    #expect(try manage(store, renamed, "delete") == nil)
    #expect(!files.fileExists(atPath: folder.appendingPathComponent("Uj.thnode").path))
    #expect(!files.fileExists(atPath: folder.appendingPathComponent(".version/Uj").path))
    let entry = try #require(try store.trashContents("proj", user: admin, unlocks: []).first { $0.original == "Uj.thnode" })
    try store.restoreTrash("proj", path: entry.path, user: admin, unlocks: [])
    let restored = try store.sheetPath(["proj", "Uj"])
    #expect(try store.versions(restored, user: admin, unlocks: []).versions.count == 2)
    #expect(try store.chat(restored, user: admin).map(\.text) == ["Szia"])
}

@Test func legacyFolderDataMovesToTheMainSheet() throws {
    let (store, root) = try makeStore()
    defer { try? FileManager.default.removeItem(at: root) }
    let project = root.appendingPathComponent("regi")
    try write(#"{"owner":"admin","guestReadable":false}"#, project.appendingPathComponent(".settings.json"))
    try write(emptySheet, project.appendingPathComponent("regi.thnode"))
    try write(emptySheet, project.appendingPathComponent(".version/0001_20261123-142530.thnode"))
    try write(#"{"id":"m1","author":"admin","time":"2026-11-23T14:25:30Z","text":"Régi üzenet"}"# + "\n", project.appendingPathComponent(".chat.jsonl"))
    try write("{}", project.appendingPathComponent("al/.settings.json"))
    try write(emptySheet, project.appendingPathComponent("al/al.thnode"))
    try write(emptySheet, project.appendingPathComponent("al/.version/0001_20261123-142530.thnode"))

    #expect(store.migrateLegacySheets() == 2)
    let files = FileManager.default
    for path in ["regi/regi.thnode", "regi/.version/regi/0001_20261123-142530.thnode", "regi/.regi.chat.jsonl",
                 "regi/al/al.thnode", "regi/al/.version/al/0001_20261123-142530.thnode"] {
        #expect(files.fileExists(atPath: root.appendingPathComponent(path).path), "\(path)")
    }
    for path in ["regi/.chat.jsonl", "regi/.version/0001_20261123-142530.thnode"] {
        #expect(!files.fileExists(atPath: root.appendingPathComponent(path).path), "\(path)")
    }
    let main = try store.sheetPath(["regi"])
    #expect(try store.versions(main, user: admin, unlocks: []).versions.count == 1)
    #expect(try store.chat(main, user: admin).map(\.text) == ["Régi üzenet"])
    #expect(store.migrateLegacySheets() == 0)
}
