import Foundation

/// YouTube-videó linkes dobozban (Public/youtube.js párja; közös esetek: Tests/Fixtures/youtube.json). A külső link, ha
/// YouTube-videóra mutat, a dobozon a videó bélyegképét és egy lejátszás jelet mutat. A bélyegkép a lap mappájában
/// tárolódik (`.youtube/<azonosító>-<méret>.jpg`): csak egyszer töltődik le, és csak akkor újra, ha a doboz mérete
/// nagyobb képet kíván (`mq` → `max`).
package enum YouTube {
    /// A videó azonosítója a webcímből (youtube.com/watch?v=, youtu.be/, /shorts/, /embed/, /live/, /v/), különben nil.
    package static func videoID(_ address: String) -> String? {
        guard let url = URL(string: address.trimmingCharacters(in: .whitespaces)),
              let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
              var host = url.host?.lowercased() else { return nil }
        for prefix in ["www.", "m.", "music."] where host.hasPrefix(prefix) { host.removeFirst(prefix.count); break }
        let parts = url.path.split(separator: "/").map(String.init)
        var id: String?
        if host == "youtu.be" { id = parts.first }
        else if host == "youtube.com" || host == "youtube-nocookie.com" {
            if parts.first == "watch" {
                id = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "v" }?.value
            } else if let first = parts.first, ["shorts", "embed", "live", "v"].contains(first), parts.count > 1 { id = parts[1] }
        }
        guard let id, isValid(id) else { return nil }
        return id
    }

    /// 11 karakter: betű, szám, `-`, `_` (a fájlnévben és a címben is biztonságos).
    package static func isValid(_ id: String) -> Bool {
        id.count == 11 && id.unicodeScalars.allSatisfy { $0.isASCII && (CharacterSet.alphanumerics.contains($0) || $0 == "-" || $0 == "_") }
    }

    /// A tárolt bélyegkép mérete a dobozhoz: `mq` (320 × 180) a kis dobozhoz, egyébként `max` (1280 × 720).
    package static func thumbSize(width: Double, height: Double) -> String {
        width <= 320 && height <= 180 ? "mq" : "max"
    }

    /// A bélyegkép címe a szerveren (`base`: a lap címe, pl. `/projekt/lap`).
    package static func thumbURL(base: String, id: String, width: Double, height: Double) -> String {
        "/api/youtube" + base + "?id=" + id + "&size=" + thumbSize(width: width, height: height)
    }

    /// A YouTube-képek címei méretenként, a próbálás sorrendjében (a `maxresdefault` nem minden videónál van).
    package static func sources(id: String, size: String) -> [String] {
        let names = size == "max" ? ["maxresdefault", "mqdefault"] : ["mqdefault"]
        return names.map { "https://i.ytimg.com/vi/" + id + "/" + $0 + ".jpg" }
    }

    /// A tárolt kép helye a lap mappájában.
    package static func file(in folder: URL, id: String, size: String) -> URL {
        folder.appendingPathComponent(".youtube", isDirectory: true).appendingPathComponent(id + "-" + size + ".jpg")
    }
}
