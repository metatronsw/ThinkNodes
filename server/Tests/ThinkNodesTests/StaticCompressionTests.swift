import Foundation
import Testing
@testable import ThinkNodes

// Előre tömörített statikus fájlok (StaticCompression.swift).

@Test func staticFilesArePrecompressedOncePerVersion() throws {
    let compression = StaticCompression()
    #expect(compression.preferred("gzip, deflate, br") == .br || StaticCompression.findTools()[.br] == nil)
    #expect(compression.preferred("gzip;q=0, identity") == nil)
    #expect(compression.preferred("deflate") == nil)
    let gzipOnly = StaticCompression(tools: StaticCompression.findTools().filter { $0.key == .gzip })
    #expect(gzipOnly.preferred("br, gzip") == .gzip)

    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("tn-compress-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let script = folder.appendingPathComponent("app.js").path
    try String(repeating: "export const value = 'ThinkNodes';\n", count: 400).write(toFile: script, atomically: true, encoding: .utf8)
    let tiny = folder.appendingPathComponent("kicsi.js").path
    try "x".write(toFile: tiny, atomically: true, encoding: .utf8)
    let picture = folder.appendingPathComponent("kep.png").path
    try Data(repeating: 7, count: 5_000).write(to: URL(fileURLWithPath: picture))

    // Az első kérés nem vár: nincs kész alak, a háttérben elkészül.
    #expect(gzipOnly.data(script, encoding: .gzip) == nil)
    let made = try #require(gzipOnly.make(script, encoding: .gzip))
    #expect(Array(made.prefix(2)) == [0x1f, 0x8b] && made.count < 2_000)
    #expect(gzipOnly.data(script, encoding: .gzip) == made)
    #expect(gzipOnly.make(tiny, encoding: .gzip) == nil && gzipOnly.make(picture, encoding: .gzip) == nil)

    // A fájl változása után a régi alak nem adható ki.
    try String(repeating: "export const other = 'ThinkNodes';\n", count: 500).write(toFile: script, atomically: true, encoding: .utf8)
    #expect(gzipOnly.data(script, encoding: .gzip) == nil)
}
