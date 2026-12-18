import Foundation
import Testing
@testable import ThinkCore
import ThinkTable

// Munkafüzet tartalmának cseréje fájlból, az egész munkafüzetre (`scope=book`, docs/munkalapok-plan.md 4.): a munkalapok név
// szerint párosítva, az újak a végére, a többi marad; a munkalapközi képlet az új értékkel számol.
@Test func workbookReimportMatchesSheetsByName() throws {
    var book = try TableWorkbook.decode(Data(#"""
        {"format":"thinknodes-table","version":2,"id":"t","styles":[{},{"b":true}],"sheets":[
        {"id":"sh-a","name":"Bevétel","size":{"rows":1,"cols":2},"cells":{"A1":{"v":1,"s":1},"B1":{"v":2}}},
        {"id":"sh-b","name":"Összesítő","size":{"rows":1,"cols":1},"cells":{"A1":{"f":"Bevétel!A1*10","v":10}}}]}
        """#.utf8))
    var source = TableWorkbook(id: "src")
    var income = TableDocument(name: "x", rows: 1, cols: 1)
    income.cells["A1"] = TableCell(v: .number(5))
    source.append(income, name: "bevétel")
    var plan = TableDocument(name: "y", rows: 1, cols: 1)
    plan.cells["A1"] = TableCell(v: .text("új"))
    source.append(plan, name: "Terv")
    try TableFiles.reimportWorkbook(&book, from: source, mode: .partial)
    #expect(book.sheets.map(\.name) == ["Bevétel", "Összesítő", "Terv"])
    #expect(book.sheets[0].id == "sh-a" && book.sheets[0].cells["A1"]?.v == .number(5) && book.sheets[0].cells["A1"]?.s == 1)
    #expect(book.sheets[1].cells["A1"]?.v == .number(50))
    #expect(book.sheets[2].cells["A1"]?.v == .text("új"))
}

/// Az xlsx export ZIP-je a beolvasón át (kicsomagolás, TableFiles.workbook) ugyanazt a munkafüzetet adja.
@Test func workbookExportsAsReadableXLSX() throws {
    var book = TableWorkbook(id: "t", name: "Füzet")
    var sheet = TableDocument(name: "x", rows: 2, cols: 1)
    sheet.cells["A1"] = TableCell(v: .number(2))
    sheet.cells["A2"] = TableCell(f: "A1*3")
    book.append(sheet, name: "Első")
    var other = TableDocument(name: "y", rows: 1, cols: 1)
    other.cells["A1"] = TableCell(f: "Első!A2+1")
    book.append(other, name: "Második")
    TableEngine.recalculate(&book)
    let file = FileManager.default.temporaryDirectory.appendingPathComponent("tn-export-" + UUID().uuidString + ".xlsx")
    defer { try? FileManager.default.removeItem(at: file) }
    try TableFiles.xlsx(book).write(to: file)
    let (back, _) = try TableFiles.workbook(file, name: "Füzet")
    #expect(back.sheets.map(\.name) == ["Első", "Második"])
    #expect(back.sheets[0].cells["A2"] == TableCell(v: .number(6), f: "A1*3"))
    #expect(back.sheets[1].cells["A1"] == TableCell(v: .number(7), f: "Első!A2+1"))
}
