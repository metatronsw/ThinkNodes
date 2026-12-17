/// Körbefuttatott szöveg egy sorának helye a címketerületen (geometry.js textSlot).
package struct TextSlot: Equatable {
    package var x: Double
    package var width: Double
    /// Ennyivel csúszott lejjebb a sor az útban lévő akadály miatt.
    package var skip: Double
}

/// A doboz sima szövegének egy sora: `wrapped`: a szöveg tördelés miatt folytatódik a következő sorban.
package struct TextRow {
    package var text: String
    package var wrapped: Bool
    package var width: Double
    package var slot: TextSlot?
}

/// Sima szöveg tördelése becsült szélesség szerint (geometry.js wrapText párja; a két oldalnak pontosan egyeznie kell).
/// `width`: egy betű szélessége, `limit`: a sor szélessége; `slots` megadásakor soronként az adja a helyet (a sor az első
/// tartalma előtt, legkésőbb a lezárásakor kéri el, soronként egyszer). A szavak közti szóközök és a sor eleji behúzás
/// megmaradnak, a tördelés helyén állók elmaradnak; az üres sor nem ad sort.
package func wrapText(_ text: String, limit: Double, slots: (() -> TextSlot)? = nil, width: (Character) -> Double) -> [TextRow] {
    var rows: [TextRow] = []
    var line = "", used = 0.0, slot: TextSlot?
    var word: [(Character, Double)] = []
    // A szó előtti szóközök száma; `opening`: a forrássor első szava előtt állunk (ezek a szóközök a behúzás).
    var spaces = 0, opening = true
    func cap() -> Double {
        guard let slots else { return limit }
        if slot == nil { slot = slots() }
        return slot!.width
    }
    func endLine(wrapped: Bool = false) {
        guard !line.isEmpty else { return }
        if slots != nil { _ = cap() }
        rows.append(TextRow(text: line, wrapped: wrapped, width: used, slot: slot))
        line = ""; used = 0; slot = nil
    }
    func endWord() {
        guard !word.isEmpty else { return }
        var wordWidth = 0.0
        for (_, size) in word { wordWidth += size }
        if used > 0 || (opening && spaces > 0) {
            let count = used > 0 ? max(1, spaces) : spaces
            let gap = width(" ") * Double(count)
            if used + gap + wordWidth <= cap() { line += String(repeating: " ", count: count); used += gap }
            else if used > 0 { endLine(wrapped: true) }
        }
        for (letter, size) in word {
            if used > 0 && used + size > cap() { endLine(wrapped: true) }
            line.append(letter)
            used += size
        }
        word.removeAll(keepingCapacity: true)
        spaces = 0
        opening = false
    }
    for letter in text {
        if letter.isNewline { endWord(); endLine(); spaces = 0; opening = true }
        else if letter.isWhitespace { endWord(); spaces += 1 }
        else { word.append((letter, width(letter))) }
    }
    endWord()
    endLine()
    return rows
}
