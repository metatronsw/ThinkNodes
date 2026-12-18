import Foundation

/// Munkalap-műveletek a munkafüzeten (Public/table/table-workbook.js párja; docs/munkalapok-plan.md): új, átnevezés,
/// másolat, törlés, áthelyezés. A rá mutató képletek átíródnak, a munkafüzet újraszámolódik.
public extension TableWorkbook {
    enum SheetProblem: Error, Equatable { case invalidName, duplicateName, limit, lastSheet, missing }

    /// Új, üres munkalap az `at` helyre (alapból a végére); név nélkül „MunkaN”. A helyét adja.
    @discardableResult
    mutating func addSheet(at: Int? = nil, name: String? = nil) throws -> Int {
        guard sheets.count < TableLimits.maxSheets else { throw SheetProblem.limit }
        if let name { try checkName(name) }
        let index = max(0, min(at ?? sheets.count, sheets.count))
        sheets.insert(TableSheet(name: name ?? uniqueName("")), at: index)
        // A nem létező munkalapra mutató képlet (#REF!) most érvényessé válhat.
        _ = TableEngine.recalculate(&self)
        return index
    }

    /// Átnevezés: a rá mutató képletek (minden munkalapon) az új nevet kapják.
    mutating func renameSheet(at index: Int, to name: String) throws {
        guard sheets.indices.contains(index) else { throw SheetProblem.missing }
        let old = sheets[index].name
        guard name != old else { return }
        try checkName(name, except: index)
        rewriteFormulas(notes: true) { TableFormula.renameSheet($0, from: old, to: name) }
        sheets[index].name = name
        _ = TableEngine.recalculate(&self)
    }

    /// Másolat a munkalap után („Név 2”), a képletei változatlanok. A másolat helyét adja.
    @discardableResult
    mutating func duplicateSheet(at index: Int) throws -> Int {
        guard sheets.indices.contains(index) else { throw SheetProblem.missing }
        guard sheets.count < TableLimits.maxSheets, cellCount + sheets[index].cells.count <= TableLimits.maxBookCells else { throw SheetProblem.limit }
        var copy = sheets[index]
        copy.id = TableWorkbook.newSheetID()
        copy.name = uniqueName(copy.name)
        sheets.insert(copy, at: index + 1)
        _ = TableEngine.recalculate(&self)
        return index + 1
    }

    /// Törlés (az utolsó munkalap nem törölhető): a rá mutató képletekből #REF! lesz.
    mutating func deleteSheet(at index: Int) throws {
        guard sheets.indices.contains(index) else { throw SheetProblem.missing }
        guard sheets.count > 1 else { throw SheetProblem.lastSheet }
        let name = sheets.remove(at: index).name
        rewriteFormulas(notes: false) { TableFormula.removeSheet($0, name: name) }
        _ = TableEngine.recalculate(&self)
    }

    /// Áthelyezés: a `from` helyről a `to` helyre. A képletek nevekkel hivatkoznak, nem változnak.
    mutating func moveSheet(from: Int, to: Int) throws {
        guard sheets.indices.contains(from), sheets.indices.contains(to) else { throw SheetProblem.missing }
        guard from != to else { return }
        sheets.insert(sheets.remove(at: from), at: to)
    }

    private func checkName(_ name: String, except: Int? = nil) throws {
        guard TableWorkbook.validSheetName(name) else { throw SheetProblem.invalidName }
        let lower = name.lowercased()
        if sheets.enumerated().contains(where: { $0.offset != except && $0.element.name.lowercased() == lower }) { throw SheetProblem.duplicateName }
    }

    /// `notes`: a rögzített értékű cella megőrzött képlete (`fx`) is (átnevezésnél igen, törlésnél nem).
    private mutating func rewriteFormulas(notes: Bool, _ rewrite: (String) -> String) {
        for s in sheets.indices {
            for (key, cell) in sheets[s].cells {
                var next = cell
                if let f = cell.f, f.contains("!") { next.f = rewrite(f) }
                if notes, let fx = cell.fx, fx.contains("!") { next.fx = rewrite(fx) }
                if next != cell { sheets[s].cells[key] = next }
            }
        }
    }
}
