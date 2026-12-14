import Foundation
import Testing
@testable import ThinkCore

// Megjelenítési képváltozatok (DisplayImage.swift, docs/kepvaltozatok-plan.md): a fejlécek, a méretszintek (64 … 4096) és a
// progresszív JPEG veszteségmentes alap változata. A két 16 × 16-os minta ugyanaz a kép progresszív, illetve alap kódolással;
// a 200 × 150-es színátmenet progresszív JPEG (ebből a 64-es és a 128-as szint készül).

private let progressiveSample = "/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAYEBQYFBAYGBQYHBwYIChAKCgkJChQODwwQFxQYGBcUFhYaHSUfGhsjHBYWICwgIyYnKSopGR8tMC0oMCUoKSj/2wBDAQcHBwoIChMKChMoGhYaKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCj/wgARCAAQABADASIAAhEBAxEB/8QAFQABAQAAAAAAAAAAAAAAAAAABQb/xAAVAQEBAAAAAAAAAAAAAAAAAAACBf/aAAwDAQACEAMQAAABi3GaCa//xAAWEAADAAAAAAAAAAAAAAAAAAAAAwT/2gAIAQEAAQUCTMJmETCJj//EABYRAQEBAAAAAAAAAAAAAAAAAAURAP/aAAgBAwEBPwExOTf/xAAXEQADAQAAAAAAAAAAAAAAAAAAAgMT/9oACAECAQE/AUpqf//EABQQAQAAAAAAAAAAAAAAAAAAACD/2gAIAQEABj8CH//EABYQAAMAAAAAAAAAAAAAAAAAAAAhMf/aAAgBAQABPyGCIogiKP/aAAwDAQACAAMAAAAQ0//EABURAQEAAAAAAAAAAAAAAAAAAABB/9oACAEDAQE/EKD/xAAUEQEAAAAAAAAAAAAAAAAAAAAA/9oACAECAQE/EA//xAAWEAADAAAAAAAAAAAAAAAAAAAAEdH/2gAIAQEAAT8QZEbEZEbE/9k="
private let baselineSample = "/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAYEBQYFBAYGBQYHBwYIChAKCgkJChQODwwQFxQYGBcUFhYaHSUfGhsjHBYWICwgIyYnKSopGR8tMC0oMCUoKSj/2wBDAQcHBwoIChMKChMoGhYaKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCj/wAARCAAQABADASIAAhEBAxEB/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAAAgEDAwIEAwUFBAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkKFhcYGRolJicoKSo0NTY3ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uHi4+Tl5ufo6erx8vP09fb3+Pn6/8QAHwEAAwEBAQEBAQEBAQAAAAAAAAECAwQFBgcICQoL/8QAtREAAgECBAQDBAcFBAQAAQJ3AAECAxEEBSExBhJBUQdhcRMiMoEIFEKRobHBCSMzUvAVYnLRChYkNOEl8RcYGRomJygpKjU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6goOEhYaHiImKkpOUlZaXmJmaoqOkpaanqKmqsrO0tba3uLm6wsPExcbHyMnK0tPU1dbX2Nna4uPk5ebn6Onq8vP09fb3+Pn6/9oADAMBAAIRAxEAPwDxjR/DedvyfpXcaP4Yzt+T9K7HQ/DedvyfpXoOh+GM7fk/Svm6OI+tG3DPE3Ly6n//2Q=="

private let gradientSample = "/9j/4AAQSkZJRgABAQAASABIAAD/2wBDAAkJCQkJCRAJCRAWEBAQFh4WFhYWHiYeHh4eHiYuJiYmJiYmLi4uLi4uLi43Nzc3NzdAQEBAQEhISEhISEhISEj/2wBDAQsMDBIREh8RER9LMyozS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0v/wgARCACWAMgDASIAAhEBAxEB/8QAGQABAQEBAQEAAAAAAAAAAAAAAgABAwQG/8QAGgEAAwEBAQEAAAAAAAAAAAAAAAEDAgYEBf/aAAwDAQACEAMQAAAB+Znvn+qJ7RCe0BPdoT2gJ7RCe7QntAT2iE92Ce0QntELpbPNPeQ2J7RCe7BPaIT2iE92Ce0QntAT2iE92hrqA11ELpbPNPeQ2J7tCe0BPaIT3aE9oC6VELpUQ12wa6iGuoDXbQuls8095DYntEJ7RC6WwXSohrqA11ENdtDXUBrqIa7YNdRC6W15p7yGxPaAultDXUBrqIa6iGu2DXUQ11Aa7aGuohrqAultebXchsa7YNdRDXUQ11Aa7aGuoDXUQ120NdQGuohrqAultebXcfsa6gNdRDXUQ12wa6iGuoDXbQ11ENdQGuohrtgultebXchsa6iGuoDXbQ11Aa6iGu2hrqA11ENdQGvdrnr2iE7Z5tdyGxrqIa7YNdRDXUQ12wa6iGvaHPXtEJ7tCe0BPaITtnm2uQpbVFbVC2qK2tq2qFtUVtbLaoraora2W1RbVs//xAAUEAEAAAAAAAAAAAAAAAAAAACA/9oACAEBAAEFAm3/AP/EABYRAQEBAAAAAAAAAAAAAAAAABEAMP/aAAgBAwEBPwFmZmZmZmZmZmZmZmZmZmZmZmZmZmZmZmZmZmZmZmZmZmZmZmZmZmZmZmZmZmZmZmZmZmZmZmZmZmZmdv/EABcRAQEBAQAAAAAAAAAAAAAAAAEAERD/2gAIAQIBAT8BGGGGGGGGGGGG2GGGGGGGGGGGG2GGGGGGGGGGGG2GGGGGGGGGGGG2GGGGGGGGGGGG2GGGGGGGGGGGG2GGGGGGGGGGGG2GGGGGGGGGGGG2GGGGGGGGGGGG2IiIiIiIjn//xAAUEAEAAAAAAAAAAAAAAAAAAACA/9oACAEBAAY/Am3/AP/EABUQAQEAAAAAAAAAAAAAAAAAAAAR/9oACAEBAAE/IYiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiIiI//2gAMAwEAAgADAAAAEGmWG2GG2mWmnQGGWmGWm2GXxJcGG2GG2lVZpZJ8mmGUl5JJ5JZps22F5pZZpZJ55MRZp5ZJ5JZ5pZMZ5pJZp5Jp5JZsp5ZJ5JZ5pZKuTpJZp5Zp6KW2mTIo4II4IYooYowv/8QAFBEBAAAAAAAAAAAAAAAAAAAAcP/aAAgBAwEBPxACAAAAAAAAAAAAAAAAAAAH/8QAFhEBAQEAAAAAAAAAAAAAAAAAATAA/9oACAECAQE/EKAAAAFQAAABUAAAAVAAAAFQAAABUAAAAVAAAAFQAAABUAAAAVAAG//EABQQAQAAAAAAAAAAAAAAAAAAAID/2gAIAQEAAT8QbYAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAD//Z"

private func sampleFolder() throws -> URL {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("thinknodes-display-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: root.appendingPathComponent("proj"), withIntermediateDirectories: true)
    return root
}

@Test func jpegHeaderTellsProgressiveFromBaseline() throws {
    let root = try sampleFolder()
    defer { try? FileManager.default.removeItem(at: root) }
    let progressive = root.appendingPathComponent("proj/a.jpg"), baseline = root.appendingPathComponent("proj/b.jpg")
    let text = root.appendingPathComponent("proj/c.jpg")
    try #require(Data(base64Encoded: progressiveSample)).write(to: progressive)
    try #require(Data(base64Encoded: baselineSample)).write(to: baseline)
    try Data("nem kép".utf8).write(to: text)
    let first = try #require(DisplayImage.jpegInfo(progressive)), second = try #require(DisplayImage.jpegInfo(baseline))
    #expect(first.progressive && first.pixels == 256)
    #expect(!second.progressive && second.pixels == 256)
    #expect(DisplayImage.jpegInfo(text) == nil)
    #expect(DisplayImage.jpegInfo(root.appendingPathComponent("proj/nincs.jpg")) == nil)
}

@Test func pngHeaderTellsSizeAndTransparency() throws {
    let root = try sampleFolder()
    defer { try? FileManager.default.removeItem(at: root) }
    // Csak a fejléc számít (IHDR, majd a szakaszok az IDAT-ig); az ellenőrzőösszeg nem.
    func png(color: UInt8, chunks: [String]) -> Data {
        var bytes: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0, 0, 13] + Array("IHDR".utf8)
        bytes += [0, 0, 1, 44, 0, 0, 0, 100, 8, color, 0, 0, 0, 0, 0, 0, 0]
        for name in chunks { bytes += [0, 0, 0, 0] + Array(name.utf8) + [0, 0, 0, 0] }
        return Data(bytes)
    }
    let cases: [(UInt8, [String], Bool)] = [(2, ["IDAT"], false), (6, ["IDAT"], true), (3, ["PLTE", "tRNS", "IDAT"], true), (2, ["IDAT", "tRNS"], false)]
    for (index, item) in cases.enumerated() {
        let file = root.appendingPathComponent("proj/\(index).png")
        try png(color: item.0, chunks: item.1).write(to: file)
        let header = try #require(DisplayImage.header(file))
        #expect(header.width == 300 && header.height == 100 && header.alpha == item.2, "\(index)")
    }
}

@Test func imageLevelsArePreparedInTheBackgroundAndPicked() throws {
    let root = try sampleFolder()
    defer { try? FileManager.default.removeItem(at: root) }
    let manager = FileManager.default
    let store = try WorksheetStore(root: root)
    let original = try #require(Data(base64Encoded: gradientSample))
    let photo = root.appendingPathComponent("proj/kep.jpg"), copy = root.appendingPathComponent("proj/masolat.JPG")
    try original.write(to: photo)
    try original.write(to: copy)
    let frame = try #require(DisplayImage.jpegFrame(photo))
    #expect(frame.progressive && frame.width == 200 && frame.height == 150)

    // Az első kérés nem vár (az eredeti megy), az előkészítés a háttérben fut.
    #expect(store.displayImage(for: photo, wanted: 100) == nil)
    DisplayImage.drain()
    let done = try #require(DisplayImage.ready(photo, root: root))
    let info = done.info
    #expect(info.width == 200 && info.height == 150 && !info.alpha && info.ext == "jpg")
    #expect(info.full == DisplayImage.available)
    if DisplayImage.scaler != "none" {
        // Csak az eredetinél kisebb szintek: 64 és 128.
        #expect(info.levels == [64, 128])
        for level in info.levels {
            let made = try #require(DisplayImage.jpegFrame(done.folder.appendingPathComponent("\(level).jpg")))
            #expect(!made.progressive && max(made.width, made.height) == level, "\(level)")
        }
        #expect(store.displayImage(for: photo, wanted: 100) == done.folder.appendingPathComponent("128.jpg"))
        #expect(store.displayImage(for: photo, wanted: 64) == done.folder.appendingPathComponent("64.jpg"))
        #expect(store.displayImage(for: photo, wanted: 1) == done.folder.appendingPathComponent("64.jpg"))
    } else {
        #expect(info.levels.isEmpty)
    }
    // Nagyobb kell a legnagyobb szintnél, vagy teljes méret: a `full.jpg` (ha van), különben az eredeti.
    let full: URL? = info.full ? done.folder.appendingPathComponent("full.jpg") : nil
    #expect(store.displayImage(for: photo, wanted: 180) == full)
    #expect(store.displayImage(for: photo, wanted: nil) == full)
    if let full { #expect(DisplayImage.jpegInfo(full)?.progressive == false && DisplayImage.jpegInfo(full)?.pixels == 30_000) }
    // Az eredeti érintetlen; az azonos tartalmú másik fájl ugyanazt a mappát kapja (a tartalom a kulcs).
    #expect(try Data(contentsOf: photo) == original)
    #expect(DisplayImage.ready(copy, root: root)?.folder == done.folder)
    // Nem raszterkép: nincs változat.
    let svg = root.appendingPathComponent("proj/rajz.svg")
    try Data("<svg xmlns=\"http://www.w3.org/2000/svg\"/>".utf8).write(to: svg)
    #expect(store.displayImage(for: svg, wanted: 64) == nil)
    // 30 nap használat nélkül a kép mappája törlődik.
    try manager.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -40 * 86_400)], ofItemAtPath: done.folder.appendingPathComponent("info.json").path)
    DisplayImage.prune(done.folder.deletingLastPathComponent(), force: true)
    #expect(!manager.fileExists(atPath: done.folder.path))
}

@Test func levelQualityFollowsSize() {
    #expect(DisplayImage.levels == [64, 128, 256, 512, 1024, 2048, 4096])
    #expect(DisplayImage.levels.map(DisplayImage.quality(for:)) == [70, 70, 70, 80, 80, 85, 85])
}
