import Testing
@testable import ThinkCore
@testable import ThinkNodes

/// A doboz sima szövegének tördelése (TextWrap.swift wrapText): a behúzás és a szavak közti szóközök megmaradnak, a
/// tördelés helyén állók elmaradnak, az üres sor nem ad sort, a markdown-jelek változatlanok.
@Test func plainTextWrapping() {
    func rows(_ text: String, _ limit: Double) -> [String] { wrapText(text, limit: limit, width: { _ in 1 }).map(\.text) }
    #expect(rows("  a  b\n\n c\n", 40) == ["  a  b", " c"])
    #expect(rows("egy kettő   három", 9) == ["egy kettő", "három"])
    #expect(rows("hosszúszó", 4) == ["hoss", "zúsz", "ó"])
    #expect(rows("# Cím **félkövér**\n- elem", 40) == ["# Cím **félkövér**", "- elem"])
    #expect(rows("", 10).isEmpty && rows("\n\n", 10).isEmpty)
    #expect(wrapText("egy kettő három", limit: 9, width: { _ in 1 }).map(\.wrapped) == [true, false])
}
