import Foundation
import Testing
@testable import ThinkCore

// Megjelenítési képváltozat (DisplayImage.swift): a progresszív JPEG felismerése és veszteségmentes alap JPEG másolata a
// szerkesztő vásznához. A két minta ugyanaz a 16 × 16-os kép progresszív, illetve alap kódolással.

private let progressiveSample = "/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAYEBQYFBAYGBQYHBwYIChAKCgkJChQODwwQFxQYGBcUFhYaHSUfGhsjHBYWICwgIyYnKSopGR8tMC0oMCUoKSj/2wBDAQcHBwoIChMKChMoGhYaKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCj/wgARCAAQABADASIAAhEBAxEB/8QAFQABAQAAAAAAAAAAAAAAAAAABQb/xAAVAQEBAAAAAAAAAAAAAAAAAAACBf/aAAwDAQACEAMQAAABi3GaCa//xAAWEAADAAAAAAAAAAAAAAAAAAAAAwT/2gAIAQEAAQUCTMJmETCJj//EABYRAQEBAAAAAAAAAAAAAAAAAAURAP/aAAgBAwEBPwExOTf/xAAXEQADAQAAAAAAAAAAAAAAAAAAAgMT/9oACAECAQE/AUpqf//EABQQAQAAAAAAAAAAAAAAAAAAACD/2gAIAQEABj8CH//EABYQAAMAAAAAAAAAAAAAAAAAAAAhMf/aAAgBAQABPyGCIogiKP/aAAwDAQACAAMAAAAQ0//EABURAQEAAAAAAAAAAAAAAAAAAABB/9oACAEDAQE/EKD/xAAUEQEAAAAAAAAAAAAAAAAAAAAA/9oACAECAQE/EA//xAAWEAADAAAAAAAAAAAAAAAAAAAAEdH/2gAIAQEAAT8QZEbEZEbE/9k="
private let baselineSample = "/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAYEBQYFBAYGBQYHBwYIChAKCgkJChQODwwQFxQYGBcUFhYaHSUfGhsjHBYWICwgIyYnKSopGR8tMC0oMCUoKSj/2wBDAQcHBwoIChMKChMoGhYaKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCgoKCj/wAARCAAQABADASIAAhEBAxEB/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAAAgEDAwIEAwUFBAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkKFhcYGRolJicoKSo0NTY3ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uHi4+Tl5ufo6erx8vP09fb3+Pn6/8QAHwEAAwEBAQEBAQEBAQAAAAAAAAECAwQFBgcICQoL/8QAtREAAgECBAQDBAcFBAQAAQJ3AAECAxEEBSExBhJBUQdhcRMiMoEIFEKRobHBCSMzUvAVYnLRChYkNOEl8RcYGRomJygpKjU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6goOEhYaHiImKkpOUlZaXmJmaoqOkpaanqKmqsrO0tba3uLm6wsPExcbHyMnK0tPU1dbX2Nna4uPk5ebn6Onq8vP09fb3+Pn6/9oADAMBAAIRAxEAPwDxjR/DedvyfpXcaP4Yzt+T9K7HQ/DedvyfpXoOh+GM7fk/Svm6OI+tG3DPE3Ly6n//2Q=="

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

@Test func progressiveJPEGGetsCachedBaselineCopy() throws {
    guard DisplayImage.available else { return }
    let root = try sampleFolder()
    defer { try? FileManager.default.removeItem(at: root) }
    let manager = FileManager.default
    let progressive = root.appendingPathComponent("proj/a.jpg"), baseline = root.appendingPathComponent("proj/b.jpg")
    let original = try #require(Data(base64Encoded: progressiveSample))
    try original.write(to: progressive)
    try #require(Data(base64Encoded: baselineSample)).write(to: baseline)

    let copy = try #require(DisplayImage.baseline(of: progressive, root: root))
    #expect(copy.deletingLastPathComponent().lastPathComponent == ".display-images")
    let info = try #require(DisplayImage.jpegInfo(copy))
    #expect(!info.progressive && info.pixels == 256)
    // Az eredeti érintetlen; a második kérés a tárolt változatot adja, ideiglenes fájl nem marad.
    #expect(try Data(contentsOf: progressive) == original)
    #expect(DisplayImage.baseline(of: progressive, root: root) == copy)
    #expect(try manager.contentsOfDirectory(atPath: copy.deletingLastPathComponent().path) == [copy.lastPathComponent])
    // Alap JPEG-hez és nem képhez nincs változat (az eredeti megy).
    #expect(DisplayImage.baseline(of: baseline, root: root) == nil)
    #expect(DisplayImage.baseline(of: root.appendingPathComponent("proj/nincs.jpg"), root: root) == nil)

    // A megváltozott fájl (más módosítási idő) új változatot kap; a régi 30 nap után törlődik.
    try manager.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -5_000)], ofItemAtPath: progressive.path)
    let next = try #require(DisplayImage.baseline(of: progressive, root: root))
    #expect(next != copy)
    try manager.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -40 * 86_400)], ofItemAtPath: copy.path)
    DisplayImage.prune(copy.deletingLastPathComponent(), force: true)
    #expect(!manager.fileExists(atPath: copy.path))
    #expect(manager.fileExists(atPath: next.path))
}

@Test func storeGivesDisplayVariantOnlyForJPEG() throws {
    guard DisplayImage.available else { return }
    let root = try sampleFolder()
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try WorksheetStore(root: root)
    let data = try #require(Data(base64Encoded: progressiveSample))
    let jpeg = root.appendingPathComponent("proj/a.JPG"), png = root.appendingPathComponent("proj/a.png")
    try data.write(to: jpeg)
    try data.write(to: png)
    #expect(store.displayImage(for: jpeg) != nil)
    #expect(store.displayImage(for: png) == nil)
}
