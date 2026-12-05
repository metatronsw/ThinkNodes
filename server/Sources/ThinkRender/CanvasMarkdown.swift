import Foundation
import cmark_gfm
import cmark_gfm_extensions

package struct MarkdownFormat: Codable, Equatable, Sendable {
    package var bold = false
    package var italic = false
    package var code = false
    package var link = false
    /// Áthúzás (`~~…~~`); csak akkor kerül a JSON-ba, ha igaz.
    package var strike: Bool? = nil
}

package struct MarkdownRun: Codable, Sendable {
    package var text: String
    package var format = MarkdownFormat()
}

package struct MarkdownBlock: Codable, Sendable {
    package enum Kind: String, Codable, Sendable {
        case body, heading, code, quote
    }

    package var kind: Kind
    package var runs: [MarkdownRun]
    /// Címsorszint (1–6), csak `heading` blokknál.
    package var level: Int? = nil
    /// Listaelem mélysége (1 = legfelső szint).
    package var indent: Int? = nil
    /// A blokk előtti üres sorok száma a forrásban: ahány sortörés, annyi üres sor marad a dobozon.
    package var blankLines: Int? = nil
}

/// A doboz szövegének blokkjai a vászonhoz (editor.js labelLayout, Rendering.swift ideaDrawing, StaticBoxes): a GitHub motorja
/// (cmark-gfm a GFM-kiterjesztésekkel, `gitHubDocument`) – ugyanaz az elemző, mint a GitHub-nézeté; régi, külön markdown-
/// formázó nincs. A szerkesztő a blokkokat a szervertől kéri (`POST /api/text/canvas`). A vászon SVG-sorai csak bekezdést,
/// címsort, kódot és idézetet ismernek: a táblázat sorai egyszerű szövegsorok (`│` választja el a cellákat, a fejléc félkövér),
/// a feladatlista jele ☐ / ☑, a lábjegyzet-hivatkozás `[n]`, a lábjegyzetek a végén; nyers HTML nem kerül át.
package func canvasMarkdown(_ source: String, limit: Int = 10_000) -> [MarkdownBlock] {
    let preview = String(source.prefix(limit))
    return gitHubDocument(preview) { document, _, _ -> [MarkdownBlock] in
        func children(_ node: UnsafeMutablePointer<cmark_node>, _ visit: (UnsafeMutablePointer<cmark_node>) -> Void) {
            var child = cmark_node_first_child(node)
            while let current = child {
                visit(current)
                child = cmark_node_next(current)
            }
        }

        func literal(_ node: UnsafeMutablePointer<cmark_node>) -> String {
            cmark_node_get_literal(node).map { String(cString: $0) } ?? ""
        }

        func inline(_ node: UnsafeMutablePointer<cmark_node>, format: MarkdownFormat, depth: Int, runs: inout [MarkdownRun]) {
            guard depth < 64 else { return }
            var format = format
            switch cmark_node_get_type(node) {
            case CMARK_NODE_TEXT:
                runs.append(MarkdownRun(text: literal(node), format: format))
                return
            case CMARK_NODE_CODE:
                format.code = true
                runs.append(MarkdownRun(text: literal(node), format: format))
                return
            case CMARK_NODE_LINEBREAK:
                runs.append(MarkdownRun(text: "\n", format: format))
                return
            case CMARK_NODE_SOFTBREAK:
                // A sor végi sortörés új sort kezd (nem olvad össze a következő sorral).
                runs.append(MarkdownRun(text: "\n", format: format))
                return
            case CMARK_NODE_STRONG: format.bold = true
            case CMARK_NODE_EMPH: format.italic = true
            case CMARK_NODE_LINK: format.link = true
            case CMARK_NODE_HTML_INLINE: return
            case CMARK_NODE_FOOTNOTE_REFERENCE:
                runs.append(MarkdownRun(text: "[\(footnote(literal(node)))]", format: format))
                return
            default:
                if String(cString: cmark_node_get_type_string(node)) == "strikethrough" { format.strike = true }
            }
            children(node) { inline($0, format: format, depth: depth + 1, runs: &runs) }
        }

        var blocks: [MarkdownBlock] = []
        var previousEnd = 0
        // A lábjegyzetek sorszáma a hivatkozás sorrendjében.
        var footnotes: [String: Int] = [:]
        func footnote(_ label: String) -> Int {
            if let number = footnotes[label] { return number }
            footnotes[label] = footnotes.count + 1
            return footnotes.count
        }
        // Az új blokk elé beírja, hány üres sor volt a forrásban az előző blokk vége óta.
        func place(_ node: UnsafeMutablePointer<cmark_node>, _ item: MarkdownBlock) {
            var item = item
            let start = Int(cmark_node_get_start_line(node))
            let blank = max(0, start - previousEnd - 1)
            if blank > 0 { item.blankLines = blank }
            previousEnd = max(previousEnd, Int(cmark_node_get_end_line(node)))
            blocks.append(item)
        }
        func block(_ node: UnsafeMutablePointer<cmark_node>, depth: Int, quote: Bool = false, list: Int = 0) {
            guard depth < 64 else { return }
            let type = cmark_node_get_type(node)
            switch type {
            case CMARK_NODE_PARAGRAPH, CMARK_NODE_HEADING:
                var runs: [MarkdownRun] = []
                inline(node, format: MarkdownFormat(), depth: 0, runs: &runs)
                if !runs.isEmpty {
                    let heading = type == CMARK_NODE_HEADING
                    place(node, MarkdownBlock(kind: heading ? .heading : quote ? .quote : .body, runs: runs,
                                              level: heading ? Int(cmark_node_get_heading_level(node)) : nil,
                                              indent: list > 0 ? list : nil))
                }
            case CMARK_NODE_CODE_BLOCK:
                place(node, MarkdownBlock(kind: .code, runs: [MarkdownRun(text: literal(node), format: MarkdownFormat(code: true))]))
            case CMARK_NODE_THEMATIC_BREAK:
                place(node, MarkdownBlock(kind: .body, runs: [MarkdownRun(text: "────")]))
            case CMARK_NODE_LIST:
                let ordered = cmark_node_get_list_type(node) == CMARK_ORDERED_LIST
                var index = Int(cmark_node_get_list_start(node))
                children(node) { item in
                    let first = blocks.count
                    block(item, depth: depth + 1, quote: quote, list: list + 1)
                    if first < blocks.count {
                        // Feladatlista: ☐ / ☑ a pötty helyett.
                        let task = String(cString: cmark_node_get_type_string(item)) == "tasklist"
                        let marker = task ? (cmark_gfm_extensions_get_tasklist_item_checked(item) ? "☑ " : "☐ ") : ordered ? "\(index). " : "• "
                        blocks[first].runs.insert(MarkdownRun(text: marker), at: 0)
                    }
                    index += 1
                }
            case CMARK_NODE_HTML_BLOCK:
                return
            case CMARK_NODE_FOOTNOTE_DEFINITION:
                let first = blocks.count
                children(node) { block($0, depth: depth + 1, quote: quote, list: list) }
                if first < blocks.count { blocks[first].runs.insert(MarkdownRun(text: "[\(footnote(literal(node)))] "), at: 0) }
            default:
                if String(cString: cmark_node_get_type_string(node)) == "table" {
                    // Táblázat: soronként egy szövegsor, a cellák között `│`, a fejléc félkövér.
                    var firstRow = true
                    children(node) { row in
                        let header = cmark_gfm_extensions_get_table_row_is_header(row) != 0
                        // Az elválasztó sor (`|---|`) nem üres sor: a sorok közvetlenül egymás alatt állnak.
                        if !firstRow { previousEnd = max(previousEnd, Int(cmark_node_get_start_line(row)) - 1) }
                        firstRow = false
                        var runs: [MarkdownRun] = [], first = true
                        children(row) { cell in
                            if !first { runs.append(MarkdownRun(text: " │ ")) }
                            first = false
                            inline(cell, format: MarkdownFormat(bold: header), depth: 0, runs: &runs)
                        }
                        place(row, MarkdownBlock(kind: quote ? .quote : .body, runs: runs, indent: list > 0 ? list : nil))
                    }
                    return
                }
                children(node) { block($0, depth: depth + 1, quote: quote || type == CMARK_NODE_BLOCK_QUOTE, list: list) }
            }
        }

        block(document, depth: 0)
        // A szomszédos, azonos formázású darabok összevonva: így a kimenet egyértelmű (a szöveg darabolása az elemzőn múlik).
        return blocks.map { block in
            var block = block
            var merged: [MarkdownRun] = []
            for run in block.runs {
                if let last = merged.indices.last, merged[last].format == run.format { merged[last].text += run.text }
                else { merged.append(run) }
            }
            block.runs = merged
            return block
        }
    } ?? []
}

package func wrapMarkdown(_ runs: [MarkdownRun], columns: Int, preformatted: Bool = false) -> [(pieces: [MarkdownRun], wrapped: Bool)] {
    wrapMarkdown(runs, limit: Double(columns), preformatted: preformatted) { _, _ in 1 }.map { ($0.pieces, $0.wrapped) }
}

/// Tördelés becsült szélesség szerint (geometry.js wrapRuns párja; a két oldalnak pontosan egyeznie kell).
/// `width(betű, formátum)` egy betű szélessége, `limit` a sor szélessége; a szóköz formátuma `nil`.
package func wrapMarkdown(_ runs: [MarkdownRun], limit: Double, preformatted: Bool = false,
                  width: (Character, MarkdownFormat?) -> Double) -> [(pieces: [MarkdownRun], wrapped: Bool, width: Double)] {
    wrapMarkdown(runs, limit: limit, slots: nil, preformatted: preformatted, width: width).map { ($0.pieces, $0.wrapped, $0.width) }
}

/// Körbefuttatott szöveg egy sorának helye a címketerületen (geometry.js textSlot).
package struct TextSlot: Equatable {
    package var x: Double
    package var width: Double
    /// Ennyivel csúszott lejjebb a sor az útban lévő akadály miatt.
    package var skip: Double
}

/// Mint fent; `slots` megadásakor a sorok szélességét soronként az adja (a sor az első tartalma előtt, legkésőbb a
/// lezárásakor kéri el, soronként egyszer), és a sor a kapott helyet magával viszi (geometry.js wrapRuns).
package func wrapMarkdown(_ runs: [MarkdownRun], limit: Double, slots: (() -> TextSlot)?, preformatted: Bool = false,
                  width: (Character, MarkdownFormat?) -> Double) -> [(pieces: [MarkdownRun], wrapped: Bool, width: Double, slot: TextSlot?)] {
    var rows: [(pieces: [MarkdownRun], wrapped: Bool, width: Double, slot: TextSlot?)] = []
    var line: [MarkdownRun] = []
    var word: [(Character, MarkdownFormat, Double)] = []
    var used = 0.0
    var slot: TextSlot?
    func cap() -> Double {
        guard let slots else { return limit }
        if slot == nil { slot = slots() }
        return slot!.width
    }

    func endLine(wrapped: Bool = false) {
        if !line.isEmpty {
            if slots != nil { _ = cap() }
            rows.append((line, wrapped, used, slot))
            slot = nil
        }
        line = []
        used = 0
    }

    func append(_ character: Character, format: MarkdownFormat?, size: Double) {
        let format = format ?? MarkdownFormat()
        if let last = line.indices.last, line[last].format == format {
            line[last].text.append(character)
        } else {
            line.append(MarkdownRun(text: String(character), format: format))
        }
        used += size
    }

    // A szavak közti szóközök mind megmaradnak (geometry.js wrapRuns); a sor elején és a tördelés helyén elmaradnak.
    var spaces = 0
    func endWord() {
        guard !word.isEmpty else { return }
        var wordWidth = 0.0
        for (_, _, size) in word { wordWidth += size }
        if used > 0 {
            let count = max(1, spaces)
            let gap = width(" ", nil) * Double(count)
            if used + gap + wordWidth > cap() { endLine(wrapped: true) }
            else {
                // Egy összegként, mint a JS-ben (a lebegőpontos összeg így pontosan egyezik).
                for _ in 1..<count { append(" ", format: nil, size: 0) }
                append(" ", format: nil, size: gap)
            }
        }
        for (character, format, size) in word {
            if used > 0 && used + size > cap() { endLine(wrapped: true) }
            append(character, format: format, size: size)
        }
        word.removeAll(keepingCapacity: true)
        spaces = 0
    }

    for run in runs {
        for character in run.text {
            if preformatted {
                if character.isNewline {
                    if line.isEmpty { line.append(MarkdownRun(text: "", format: run.format)) }
                    endLine()
                } else {
                    let size = width(character, run.format)
                    if used > 0 && used + size > cap() { endLine(wrapped: true) }
                    append(character, format: run.format, size: size)
                }
            } else if character.isNewline {
                endWord()
                endLine()
                spaces = 0
            } else if character.isWhitespace {
                endWord()
                spaces += 1
            } else {
                word.append((character, run.format, width(character, run.format)))
            }
        }
    }
    endWord()
    endLine()
    return rows
}
