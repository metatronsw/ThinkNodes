import Foundation
import Testing
@testable import ThinkTable

// Excel-munkafüzet beolvasása (TableXLSX): a csomag részei kézzel írt XML-ből (a ZIP-et a ThinkCore bontja ki).

private let main = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
private let officeRelations = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"

private func workbook(sheets: [(name: String, xml: String, state: String?)], strings: [String] = [], styles: String? = nil,
                      date1904: Bool = false) -> [String: Data] {
    var parts: [String: Data] = [:]
    let entries = sheets.enumerated().map { index, sheet in
        "<sheet name=\"\(sheet.name)\" sheetId=\"\(index + 1)\" r:id=\"rId\(index + 1)\"\(sheet.state.map { " state=\"\($0)\"" } ?? "")/>"
    }.joined()
    parts["xl/workbook.xml"] = Data("""
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <workbook xmlns="\(main)" xmlns:r="\(officeRelations)"><workbookPr\(date1904 ? " date1904=\"1\"" : "")/><sheets>\(entries)</sheets></workbook>
        """.utf8)
    var relations = sheets.indices.map {
        "<Relationship Id=\"rId\($0 + 1)\" Type=\"\(officeRelations)/worksheet\" Target=\"worksheets/sheet\($0 + 1).xml\"/>"
    }
    relations.append("<Relationship Id=\"rIdS\" Type=\"\(officeRelations)/sharedStrings\" Target=\"sharedStrings.xml\"/>")
    relations.append("<Relationship Id=\"rIdT\" Type=\"\(officeRelations)/styles\" Target=\"/xl/styles.xml\"/>")
    parts["xl/_rels/workbook.xml.rels"] = Data("""
        <?xml version="1.0" encoding="UTF-8"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">\(relations.joined())</Relationships>
        """.utf8)
    for (index, sheet) in sheets.enumerated() {
        parts["xl/worksheets/sheet\(index + 1).xml"] = Data("<worksheet xmlns=\"\(main)\">\(sheet.xml)</worksheet>".utf8)
    }
    let items = strings.map { "<si><t xml:space=\"preserve\">\($0)</t></si>" }.joined()
    parts["xl/sharedStrings.xml"] = Data("<sst xmlns=\"\(main)\" count=\"\(strings.count)\">\(items)</sst>".utf8)
    if let styles { parts["xl/styles.xml"] = Data("<styleSheet xmlns=\"\(main)\">\(styles)</styleSheet>".utf8) }
    return parts
}

private func read(_ parts: [String: Data]) throws -> [TableXLSX.Sheet] { try TableXLSX.read(name: "Munkafüzet") { parts[$0] } }

@Test func xlsxValuesAndSheets() throws {
    let first = """
        <sheetData>
        <row r="1"><c r="A1" t="s"><v>0</v></c><c r="B1" t="s"><v>1</v></c></row>
        <row r="2"><c r="A2"><v>12.5</v></c><c r="B2" t="b"><v>1</v></c><c r="C2" t="e"><v>#N/A</v></c></row>
        <row r="3"><c r="A3" t="inlineStr"><is><t>Szöveg</t><rPh><t>x</t></rPh></is></c><c r="B3" t="str"><f>"a"&amp;"b"</f><v>ab</v></c></row>
        </sheetData>
        """
    let sheets = try read(workbook(sheets: [("Bevétel", first, nil), ("Rejtett", "<sheetData/>", "hidden"), ("Üres", "<sheetData/>", nil)],
                                   strings: ["Név", "Összeg"]))
    #expect(sheets.map(\.name) == ["Bevétel", "Üres"])
    let document = sheets[0].document
    #expect(document.name == "Bevétel")
    #expect(document.size == TableSize(rows: 3, cols: 3))
    #expect(document[CellAddress("A1")!]?.v == .text("Név"))
    #expect(document[CellAddress("A2")!]?.v == .number(12.5))
    #expect(document[CellAddress("B2")!]?.v == .bool(true))
    #expect(document[CellAddress("C2")!]?.v == .error("#N/A"))
    #expect(document[CellAddress("A3")!]?.v == .text("Szöveg"))
    // A `&` összefűzés a motor része: a képlet átjön.
    #expect(document[CellAddress("B3")!]?.f == "\"a\"&\"b\"")
    #expect(sheets[0].truncated == false)
    #expect(sheets[1].document.size == TableSize(rows: 1, cols: 1))
}

@Test func xlsxFormulas() throws {
    let xml = """
        <sheetData>
        <row r="1"><c r="A1"><v>2</v></c><c r="B1"><f t="shared" ref="B1:B3" si="0">A1*10</f><v>20</v></c><c r="C1"><f>_xlfn.CONCAT(A1,"x")</f><v>0</v></c></row>
        <row r="2"><c r="A2"><v>3</v></c><c r="B2"><f t="shared" si="0"/><v>30</v></c><c r="C2"><f>Munka2!A1</f><v>7</v></c></row>
        <row r="3"><c r="A3"><v>4</v></c><c r="B3"><f t="shared" si="0"/><v>40</v></c><c r="C3"><f>NPV(0.1,A1:A3)</f><v>8</v></c></row>
        <row r="4"><c r="A4"><f>SUM(A1:A3)</f><v>9</v></c><c r="B4"><f t="array" ref="B4">SUM(A1:A3*2)</f><v>18</v></c><c r="C4"><f>IF(A1&gt;1,";",1)</f><v>1</v></c></row>
        </sheetData>
        """
    let document = try read(workbook(sheets: [("Képletek", xml, nil)]))[0].document
    #expect(document[CellAddress("B2")!]?.f == "A2*10")
    #expect(document[CellAddress("B3")!]?.f == "A3*10")
    #expect(document[CellAddress("B3")!]?.v == .number(40))
    #expect(document[CellAddress("C1")!]?.f == "CONCAT(A1,\"x\")")
    #expect(document[CellAddress("C1")!]?.v == .text("2x"))   // a motor újraszámolja
    #expect(document[CellAddress("A4")!]?.f == "SUM(A1:A3)")
    // Nem támogatott: másik munkalap, ismeretlen függvény, tömbképlet, pontosvessző – a tárolt érték marad, `fx` jellel.
    #expect(document[CellAddress("C2")!] == TableCell(v: .number(7), fx: "Munka2!A1"))
    #expect(document[CellAddress("C3")!] == TableCell(v: .number(8), fx: "NPV(0.1,A1:A3)"))
    #expect(document[CellAddress("B4")!] == TableCell(v: .number(18), fx: "SUM(A1:A3*2)"))
    #expect(document[CellAddress("C4")!]?.fx == "IF(A1>1,\";\",1)")
}

@Test func xlsxStylesAndSizes() throws {
    let styles = """
        <numFmts count="3"><numFmt numFmtId="164" formatCode="#,##0.00\\ &quot;Ft&quot;"/><numFmt numFmtId="165" formatCode="yyyy/mm/dd\\ hh:mm"/>
        <numFmt numFmtId="166" formatCode="[$€-40E]\\ #,##0"/></numFmts>
        <fonts count="2"><font><sz val="11"/><color theme="1"/><name val="Calibri"/></font><font><b/><i/><u/><color rgb="FFFF0000"/></font></fonts>
        <fills count="3"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill>
        <fill><patternFill patternType="solid"><fgColor rgb="FFFFFF00"/><bgColor indexed="64"/></patternFill></fill></fills>
        <borders count="2"><border><left/><right/><top/><bottom/><diagonal/></border>
        <border><left style="thin"><color rgb="FF0000FF"/></left><right/><top style="double"/><bottom style="mediumDashed"/></border></borders>
        <cellStyleXfs count="1"><xf numFmtId="0" fontId="1" fillId="2" borderId="1"/></cellStyleXfs>
        <cellXfs count="6"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/>
        <xf numFmtId="164" fontId="1" fillId="2" borderId="1" applyNumberFormat="1"><alignment horizontal="center"/></xf>
        <xf numFmtId="165" fontId="0" fillId="0" borderId="0"/><xf numFmtId="10" fontId="0" fillId="0" borderId="0"/>
        <xf numFmtId="166" fontId="0" fillId="0" borderId="0"/><xf numFmtId="14" fontId="0" fillId="2" borderId="0"/></cellXfs>
        <dxfs count="1"><dxf><font><b/></font><fill><patternFill><bgColor rgb="FF00FF00"/></patternFill></fill></dxf></dxfs>
        """
    let xml = """
        <cols><col min="1" max="2" width="20" customWidth="1"/><col min="3" max="16384" width="9"/></cols>
        <sheetData>
        <row r="1" ht="30" customHeight="1"><c r="A1" s="1"><v>1234.5</v></c><c r="B1" s="2"><v>45000.5</v></c><c r="C1" s="3"><v>0.125</v></c></row>
        <row r="2"><c r="A2" s="4"><v>99</v></c><c r="B2" s="5"/><c r="C2" s="0"/></row>
        </sheetData>
        """
    let document = try read(workbook(sheets: [("Stílus", xml, nil)], styles: styles))[0].document
    let a1 = document.style(of: document[CellAddress("A1")!])
    #expect(a1.b == true && a1.i == true && a1.u == true)
    #expect(a1.color == "#ff0000")
    #expect(a1.fill == "#ffff00")
    #expect(a1.align == "center")
    #expect(a1.fmt == NumberFormat(kind: "currency", dec: 2, symbol: "Ft"))
    #expect(a1.border == CellBorder(top: BorderLine(w: 3, style: "double"), bottom: BorderLine(w: 2, style: "dashed"),
                                    left: BorderLine(w: 1, color: "#0000ff")))
    #expect(document.style(of: document[CellAddress("B1")!]).fmt == NumberFormat(kind: "date", pattern: "yyyy.MM.dd. HH:mm"))
    #expect(document.style(of: document[CellAddress("C1")!]).fmt == NumberFormat(kind: "percent", dec: 2))
    #expect(document.style(of: document[CellAddress("A2")!]).fmt == NumberFormat(kind: "currency", dec: 0, symbol: "€", before: true))
    // A csak kitöltött üres cella megmarad, a formázatlan üres nem.
    #expect(document[CellAddress("B2")!] != nil)
    #expect(document[CellAddress("C2")!] == nil)
    #expect(document.cols?["A"]?.w == 145)
    #expect(document.cols?["C"]?.w == 68)
    #expect(document.cols?["D"] == nil)
    #expect(document.rows?["1"]?.h == 40)
    #expect(document.size == TableSize(rows: 2, cols: 3))
}

@Test func xlsxDates1904() throws {
    let styles = "<cellXfs count=\"2\"><xf numFmtId=\"0\"/><xf numFmtId=\"14\"/></cellXfs>"
    let xml = "<sheetData><row r=\"1\"><c r=\"A1\" s=\"1\"><v>0</v></c><c r=\"B1\"><v>0</v></c><c r=\"C1\" t=\"d\"><v>2024-02-29T12:00:00</v></c></row></sheetData>"
    let document = try read(workbook(sheets: [("Dátum", xml, nil)], styles: styles, date1904: true))[0].document
    // 1904-01-01 az 1900-as rendszerben 1462; a nem dátum formátumú szám nem tolódik el.
    #expect(document[CellAddress("A1")!]?.v == .number(1462))
    #expect(document[CellAddress("B1")!]?.v == .number(0))
    #expect(document[CellAddress("C1")!]?.v == .number(TableFormat.serial(year: 2024, month: 2, day: 29, hour: 12)))
}

@Test func xlsxLimitsAndMissingReferences() throws {
    // Hivatkozás nélküli cellák és sorok: egymás után; 100 oszlop fölött és 1000 sor fölött levágva.
    let wide = (0..<105).map { "<c><v>\($0)</v></c>" }.joined()
    let rows = (0..<1002).map { "<row>\($0 == 0 ? wide : "<c><v>1</v></c>")</row>" }.joined()
    let sheet = try read(workbook(sheets: [("Nagy", "<sheetData>\(rows)</sheetData>", nil)]))[0]
    #expect(sheet.truncated)
    #expect(sheet.document.size == TableSize(rows: 1000, cols: 100))
    #expect(sheet.document[CellAddress("CV1")!]?.v == .number(99))
    #expect(sheet.document[CellAddress("A1000")!]?.v == .number(1))
}

@Test func xlsxNumberFormats() {
    #expect(TableXLSX.numberFormat(id: 0, code: nil) == nil)
    #expect(TableXLSX.numberFormat(id: 3, code: nil) == NumberFormat(kind: "number", dec: 0, group: true))
    #expect(TableXLSX.numberFormat(id: 2, code: nil) == NumberFormat(kind: "number", dec: 2))
    #expect(TableXLSX.numberFormat(id: 49, code: nil) == NumberFormat(kind: "text"))
    #expect(TableXLSX.numberFormat(id: 13, code: nil) == NumberFormat(kind: "fraction", dec: 99))
    #expect(TableXLSX.numberFormat(id: 21, code: nil) == NumberFormat(kind: "date", pattern: "HH:mm:ss"))
    #expect(TableXLSX.numberFormat(id: 164, code: "General") == nil)
    #expect(TableXLSX.numberFormat(id: 164, code: "0.00E+00") == nil)
    #expect(TableXLSX.numberFormat(id: 164, code: "\"$\"#,##0.00") == NumberFormat(kind: "currency", dec: 2, symbol: "$", before: true))
    #expect(TableXLSX.numberFormat(id: 164, code: "[Red]0.0;[Blue]-0.0") == NumberFormat(kind: "number", dec: 1))
    #expect(TableXLSX.numberFormat(id: 164, code: "[h]:mm") == NumberFormat(kind: "date", pattern: "HH:mm"))
    #expect(TableXLSX.supported("SUM(A:A)") == "SUM(A:A)")
    #expect(TableXLSX.supported("MyName*2") == nil)
    #expect(TableXLSX.supported("{1,2}") == nil)
}

@Test func xlsxNotWorkbook() {
    #expect(throws: TableXLSX.Problem.notWorkbook) { try TableXLSX.read(name: "x") { _ in nil } }
}

/// Egy munkafüzetbe: a munkalapközi képlet megmarad (a rejtett munkalapra mutató helyén a tárolt érték), a tiltott
/// karakteres munkalapnév megtisztul, és a rá mutató képletek követik (docs/munkalapok-plan.md).
@Test func xlsxWorkbookKeepsSheetReferences() throws {
    let first = #"<sheetData><row r="1"><c r="A1"><v>5</v></c><c r="B1"><f>Összesítő!A1*2</f><v>0</v></c><c r="C1"><f>'Év!'!A1</f><v>0</v></c></row></sheetData>"#
    let second = #"<sheetData><row r="1"><c r="A1"><f>'Bevétel 2024'!A1+1</f><v>0</v></c><c r="B1"><f>Rejtett!A1</f><v>9</v></c></row></sheetData>"#
    let third = #"<sheetData><row r="1"><c r="A1"><v>3</v></c></row></sheetData>"#
    let parts = workbook(sheets: [("Bevétel 2024", first, nil), ("Összesítő", second, nil), ("Rejtett", "<sheetData/>", "hidden"), ("Év!", third, nil)])
    let (book, truncated) = try TableXLSX.workbook(name: "Füzet") { parts[$0] }
    #expect(!truncated && book.name == "Füzet")
    #expect(book.sheets.map(\.name) == ["Bevétel 2024", "Összesítő", "Év"])
    #expect(Set(book.sheets.map(\.id)).count == 3)
    #expect(book.sheets[0].cells["B1"] == TableCell(v: .number(12), f: "Összesítő!A1*2"))
    #expect(book.sheets[0].cells["C1"] == TableCell(v: .number(3), f: "Év!A1"))
    #expect(book.sheets[1].cells["A1"] == TableCell(v: .number(6), f: "'Bevétel 2024'!A1+1"))
    #expect(book.sheets[1].cells["B1"] == TableCell(v: .number(9), fx: "Rejtett!A1"))
    // Önálló munkalapként (szétszedve) a munkalapközi képlet helyén a tárolt érték marad.
    let alone = try read(parts)
    #expect(alone[0].document.cells["B1"] == TableCell(v: .number(0), fx: "Összesítő!A1*2"))
}

/// Export → import (docs/munkalapok-plan.md 5. fázis): a munkalapok, értékek, képletek (munkalapközi is), stílusok,
/// számformátumok, oszlopszélességek és sormagasságok visszajönnek.
@Test func xlsxExportRoundTrip() throws {
    var book = TableWorkbook(id: "t", name: "Füzet")
    var first = TableDocument(name: "Füzet", rows: 3, cols: 3)
    first.cells["A1"] = TableCell(v: .text("Tétel <&> \"x\""), s: book.styleIndex(CellStyle(b: true, fill: "#ffcc00", align: "center")))
    first.cells["B1"] = TableCell(v: .number(1234.5), s: book.styleIndex(CellStyle(fmt: NumberFormat(kind: "currency", dec: 0, group: true, symbol: "Ft"))))
    first.cells["C1"] = TableCell(v: .number(0.25), s: book.styleIndex(CellStyle(fmt: NumberFormat(kind: "percent", dec: 1))))
    first.cells["A2"] = TableCell(v: .bool(true))
    first.cells["B2"] = TableCell(v: .number(46000), s: book.styleIndex(CellStyle(fmt: NumberFormat(kind: "date", pattern: "yyyy.MM.dd."))))
    first.cells["C2"] = TableCell(v: .text("szöveg"), s: book.styleIndex(CellStyle(i: true, u: true, o: true, color: "#336699",
        border: CellBorder(top: BorderLine(w: 2), bottom: BorderLine(w: 1, color: "#ff0000", style: "dashed")))))
    first.cells["A3"] = TableCell(f: "SUM(B1:B2)")
    first.cells["B3"] = TableCell(f: "CONCAT(\"a\",XLOOKUP(2,B1:C1,B1:C1,\"igen\"))")
    first.cells["C3"] = TableCell(v: .number(7), fx: "WEBSERVICE(\"x\")")
    first.styles = book.styles
    first.cols = ["A": ColumnInfo(w: 180)]
    first.rows = ["2": RowInfo(h: 40)]
    book.sheets = [TableWorkbook.sheet(from: first, id: "sh-1", name: "Bevétel 2024")]
    var second = TableDocument(name: "x", rows: 1, cols: 1)
    second.cells["A1"] = TableCell(f: "'Bevétel 2024'!A3*2")
    second.grid = false
    book.append(second, name: "Összesítő")
    TableEngine.recalculate(&book)

    var parts: [String: Data] = [:]
    for (path, data) in TableExportXLSX.parts(book) { parts[path] = data }
    #expect(parts["[Content_Types].xml"] != nil && parts["xl/worksheets/sheet2.xml"] != nil)
    #expect(String(decoding: parts["xl/worksheets/sheet1.xml"]!, as: UTF8.self).contains("<f>_xlfn.CONCAT(&quot;a&quot;,_xlfn.XLOOKUP(2,B1:C1,B1:C1,&quot;igen&quot;))</f>"))
    for (path, data) in parts where path.hasSuffix(".xml") || path.hasSuffix(".rels") {
        #expect(XMLParser(data: data).parse(), "Nem érvényes XML: \(path)")
    }
    let (back, truncated) = try TableXLSX.workbook(name: "Füzet") { parts[$0] }
    #expect(!truncated && back.sheets.map(\.name) == ["Bevétel 2024", "Összesítő"])
    let a = back.document(0), b = back.document(1)
    let style = { (doc: TableDocument, key: String) in doc.cells[key]?.s.map { doc.styles[$0] } ?? CellStyle() }
    #expect(a.cells["A1"]?.v == .text("Tétel <&> \"x\"") && style(a, "A1") == CellStyle(b: true, fill: "#ffcc00", align: "center"))
    #expect(a.cells["B1"]?.v == .number(1234.5) && style(a, "B1").fmt == NumberFormat(kind: "currency", dec: 0, group: nil, symbol: "Ft"))
    #expect(style(a, "C1").fmt == NumberFormat(kind: "percent", dec: 1))
    #expect(a.cells["A2"]?.v == .bool(true) && style(a, "B2").fmt == NumberFormat(kind: "date", pattern: "yyyy.MM.dd."))
    #expect(style(a, "C2") == CellStyle(i: true, u: true, o: true, color: "#336699",
        border: CellBorder(top: BorderLine(w: 2), bottom: BorderLine(w: 1, color: "#ff0000", style: "dashed"))))
    #expect(a.cells["A3"]?.f == "SUM(B1:B2)" && a.cells["A3"]?.v == .number(47234.5))
    #expect(a.cells["B3"]?.f == "CONCAT(\"a\",XLOOKUP(2,B1:C1,B1:C1,\"igen\"))" && a.cells["B3"]?.v == .text("aigen"))
    #expect(a.cells["C3"]?.v == .number(7))
    #expect(a.cols?["A"]?.w == 180 && a.rows?["2"]?.h == 40)
    #expect(b.cells["A1"]?.f == "'Bevétel 2024'!A3*2" && b.cells["A1"]?.v == .number(94469))
}

/// Témaszín (árnyalással) és indexelt szín a betű-, kitöltő- és keretszínben (2026-12-19).
@Test func xlsxThemeAndIndexedColors() throws {
    let styles = """
        <fonts count="3"><font><sz val="11"/></font><font><color theme="4"/></font><font><color indexed="10"/></font></fonts>
        <fills count="3"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill>
        <fill><patternFill patternType="solid"><fgColor theme="5" tint="0.5"/></patternFill></fill></fills>
        <borders count="2"><border/><border><bottom style="thin"><color theme="1"/></bottom></border></borders>
        <cellXfs count="4"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/><xf fontId="1"/><xf fontId="2" fillId="2"/><xf borderId="1"/></cellXfs>
        """
    var parts = workbook(sheets: [("Színek", "<sheetData><row r=\"1\"><c r=\"A1\" s=\"1\"><v>1</v></c><c r=\"B1\" s=\"2\"><v>2</v></c><c r=\"C1\" s=\"3\"><v>3</v></c></row></sheetData>", nil)], styles: styles)
    parts["xl/theme/theme1.xml"] = Data("""
        <a:theme xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"><a:themeElements><a:clrScheme name="Office">
        <a:dk1><a:sysClr val="windowText" lastClr="000000"/></a:dk1><a:lt1><a:sysClr val="window" lastClr="FFFFFF"/></a:lt1>
        <a:dk2><a:srgbClr val="44546A"/></a:dk2><a:lt2><a:srgbClr val="E7E6E6"/></a:lt2>
        <a:accent1><a:srgbClr val="4472C4"/></a:accent1><a:accent2><a:srgbClr val="ED7D31"/></a:accent2><a:accent3><a:srgbClr val="A5A5A5"/></a:accent3>
        <a:accent4><a:srgbClr val="FFC000"/></a:accent4><a:accent5><a:srgbClr val="5B9BD5"/></a:accent5><a:accent6><a:srgbClr val="70AD47"/></a:accent6>
        <a:hlink><a:srgbClr val="0563C1"/></a:hlink><a:folHlink><a:srgbClr val="954F72"/></a:folHlink>
        </a:clrScheme></a:themeElements></a:theme>
        """.utf8)
    let sheet = try #require(try read(parts).first).document
    let style = { (key: String) in sheet.cells[key]?.s.map { sheet.styles[$0] } ?? CellStyle() }
    #expect(style("A1").color == "#4472c4")
    #expect(style("B1").color == "#ff0000")
    // accent2 (ED7D31) 50%-kal világosítva.
    #expect(style("B1").fill == "#f6beab" || style("B1").fill == "#f6bea9" || style("B1").fill?.hasPrefix("#f6be") == true)
    #expect(style("C1").border?.bottom?.color == "#000000")
}
