import Foundation
import Testing
@testable import ThinkCore
@testable import ThinkNodes

/// Külső link-előnézet: belső hálózati címet nem kér le, az og:image-et mindkét attribútum-sorrendben megtalálja.
@Test func linkPreviewBlocksPrivateTargetsAndReadsOpenGraph() throws {
    for blocked in ["http://localhost/", "http://127.0.0.1/admin", "http://10.0.0.5/", "http://192.168.1.1/", "http://169.254.169.254/latest",
                    "http://[::1]/", "ftp://example.com/", "http://example.com:8080/", "http://172.16.0.1/"] {
        #expect(throws: (any Error).self, "\(blocked)") { try LinkPreviews.checkPublic(URL(string: blocked)!) }
    }
    #expect(LinkPreviews.publicIPv4(0x0808_0808))
    #expect(!LinkPreviews.publicIPv6([0xFE, 0x80] + Array(repeating: 0, count: 14)))
    #expect(!LinkPreviews.publicIPv6(Array(repeating: 0, count: 10) + [0xFF, 0xFF, 127, 0, 0, 1]))
    let html = #"<head><title>Cím &amp; más</title><meta content="/kep.png" property="og:image"><meta name="twitter:image" content="b.png"></head>"#
    #expect(LinkPreviews.metaContent(LinkPreviews.head(html), ["og:image"]) == "/kep.png")
    #expect(LinkPreviews.metaContent(LinkPreviews.head(#"<meta property='og:image' content='https://x/y.jpg'>"#), ["og:image"]) == "https://x/y.jpg")
    #expect(LinkPreviews.decodeEntities(LinkPreviews.head(html).title ?? "") == "Cím & más")
    #expect(LinkPreviews.imageExtension(Data("<svg".utf8)) == nil)
}

/// Az oldal fejlécének olvasása: attribútumsorrend, idézőjelek, kis- és nagybetű; és hibás vagy támadó szándékú oldalnál is
/// egy menetben végez (SECURITY.md H4).
@Test(.timeLimit(.minutes(1))) func linkPreviewHeadIsReadInOnePass() {
    let head = LinkPreviews.head(#"""
        <HTML><title lang="hu">Első</title><title>Második</title><metadata property="og:title" content="nem">
        <META content="It's" data-x=1 Property = "OG:Title"><meta name=twitter:title content=egyszerű /><meta property="og:image" content="">
        <meta property="og:image" content='/a.png?x="1"'><meta property="og:image" content="/b.png">
        """#)
    #expect(head.title == "Első")
    #expect(LinkPreviews.metaContent(head, ["og:title", "twitter:title"]) == "It's")
    #expect(LinkPreviews.metaContent(head, ["hiányzik", "twitter:title"]) == "egyszerű")
    #expect(LinkPreviews.metaContent(head, ["og:image"]) == #"/a.png?x="1""#)
    for piece in ["<meta property=\"og:title\" ", "<meta content=\"a\" ", "<meta ", "<meta a='", "<title", "<title>", "<", "<meta property=", "\" "] {
        _ = LinkPreviews.head(String(repeating: piece, count: 400_000 / piece.utf8.count))
        _ = LinkPreviews.head("<meta" + String(repeating: piece, count: 60_000))
    }
    #expect(LinkPreviews.head("<meta property=\"og:title\"").meta.isEmpty && LinkPreviews.head("<title>").title == nil)
}
