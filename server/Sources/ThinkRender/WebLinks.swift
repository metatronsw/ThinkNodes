import Foundation

// A .web prezentációk hivatkozásának tiszta (szervertől független) részei: a rajzmodell és a rajzolás ezekre épül;
// a kiszolgálás (WebPresentationRequest, WebScreenshot) a ThinkCore-ban van.

package struct WebPresentationReference: Sendable {
    package let folders: [String]
    package let name: String

    package init(_ reference: String) throws {
        let parts: [String] = reference.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        guard let directory = parts.last, directory.hasSuffix(".web") else { throw RenderError(.notFound) }
        var segments: [String] = ["project"]
        segments.append(contentsOf: parts.dropLast())
        segments.append(String(directory.dropLast(4)))
        let checked = try WorksheetPath(segments)
        self.folders = Array(checked.parts.dropFirst().dropLast())
        name = checked.name
    }

    package var relativePath: String { (folders + [name + ".web"]).joined(separator: "/") }

    /// A .web oldal címe: a lemezen lévő útvonal (`/projekt/mappa/név.web/`). A `web` szó így sehol nem foglalt
    /// (a korábbi `/projekt/mappa/web/név/` cím megszűnt).
    package func url(in project: String) -> String {
        "/" + (([project] + folders).map(WorksheetPath.encodeSegment) + [encodeWebAsset(name + ".web")]).joined(separator: "/") + "/"
    }
}

/// A prezentáció egy fájljának címszegmense: százalékkódolva, a pont megtartva.
package func encodeWebAsset(_ value: String) -> String {
    WorksheetPath.encodeSegment(value).replacingOccurrences(of: "%2E", with: ".")
}

/// A .web előnézeti kép mérete a doboz méretéhez: 8-as lépcsőkre kerekítve, 64 és 16 000 között (Idea.webSide).
package func webPreviewBoxSize(width: Double?, height: Double?) -> (width: Int, height: Int)? {
    guard let width, let height, width.isFinite, height.isFinite else { return nil }
    func step(_ value: Double) -> Int { Int((min(max(value, 64), Idea.webSide) / 8).rounded()) * 8 }
    return (step(width), step(height))
}

/// A rajzoláshoz kellő statikus fájlok (témák, dobozfajták, ikonok) mappája: a munkakönyvtár `Public` mappája (a szerver
/// a saját mappájából indul; a natív kliens a csomagjából adhatja meg).
package enum RenderResources {
    nonisolated(unsafe) private static var custom: String?
    package static var publicDirectory: String {
        get { custom ?? FileManager.default.currentDirectoryPath + "/Public/" }
        set { custom = newValue }
    }
}
