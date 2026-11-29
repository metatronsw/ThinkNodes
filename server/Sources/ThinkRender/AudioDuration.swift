import Foundation

/// Hangfájl hossza a fájl fejlécéből (dekódolás nélkül), az önálló SVG lejátszójához („0:00 / 1:23”, mint a szerkesztőben
/// a betöltött hang hossza). WAV, MP3 (CBR, Xing / Info / VBRI), Ogg Vorbis / Opus, FLAC, MP4 / M4A, ADTS AAC.
/// nil: ismeretlen vagy sérült fájl. Csak a fájl elejét és végét olvassa (legfeljebb néhány száz KB-ot).
package enum AudioDuration {
    package static func seconds(of url: URL) -> Double? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        guard let size = try? handle.seekToEnd(), size > 12 else { return nil }
        let file = Reader(handle: handle, size: Int(size))
        let head = file.read(0, 16)
        func starts(_ text: String, at offset: Int = 0) -> Bool {
            let bytes = Array(text.utf8)
            return head.count >= offset + bytes.count && Array(head[offset..<offset + bytes.count]) == bytes
        }
        let value: Double?
        if starts("RIFF") && starts("WAVE", at: 8) { value = wav(file) }
        else if starts("fLaC") { value = flac(file) }
        else if starts("OggS") { value = ogg(file) }
        else if starts("ftyp", at: 4) { value = mp4(file) }
        else if head.count >= 2, head[0] == 0xFF, head[1] & 0xF6 == 0xF0 { value = adts(file) }
        else { value = mp3(file) }
        guard let value, value.isFinite, value > 0, value < 360_000 else { return nil }
        return value
    }

    /// A szerkesztő órája (audio-player.js clock): perc:másodperc, a másodperc lefelé kerekítve.
    package static func clock(_ seconds: Double) -> String {
        let whole = Int(max(0, seconds).rounded(.down))
        return "\(whole / 60):" + (whole % 60 < 10 ? "0" : "") + "\(whole % 60)"
    }

    /// Bájtok a fájl adott helyéről.
    package struct Reader {
        package let handle: FileHandle
        package let size: Int
        package func read(_ offset: Int, _ count: Int) -> [UInt8] {
            guard offset >= 0, offset < size, count > 0 else { return [] }
            guard (try? handle.seek(toOffset: UInt64(offset))) != nil,
                  let data = try? handle.read(upToCount: min(count, size - offset)) else { return [] }
            return Array(data)
        }
    }

    package static func le(_ bytes: [UInt8], _ at: Int, _ count: Int) -> UInt64 {
        guard at >= 0, at + count <= bytes.count else { return 0 }
        return (0..<count).reduce(UInt64(0)) { $0 | UInt64(bytes[at + $1]) << (8 * UInt64($1)) }
    }

    package static func be(_ bytes: [UInt8], _ at: Int, _ count: Int) -> UInt64 {
        guard at >= 0, at + count <= bytes.count else { return 0 }
        return (0..<count).reduce(UInt64(0)) { $0 << 8 | UInt64(bytes[at + $1]) }
    }

    private static func text(_ bytes: [UInt8], _ at: Int, _ count: Int) -> String {
        guard at >= 0, at + count <= bytes.count else { return "" }
        return String(decoding: bytes[at..<at + count], as: UTF8.self)
    }

    /// WAV: a `data` darab mérete / a `fmt ` darab bájtsebessége.
    package static func wav(_ file: Reader) -> Double? {
        var offset = 12, byteRate: UInt64 = 0
        for _ in 0..<64 {
            let header = file.read(offset, 8)
            guard header.count == 8 else { return nil }
            let id = text(header, 0, 4), length = Int(le(header, 4, 4))
            if id == "fmt " { byteRate = le(file.read(offset + 8, 16), 8, 4) }
            if id == "data" {
                guard byteRate > 0 else { return nil }
                // Streamelt felvételnél a méret helyén 0 vagy 0xFFFFFFFF állhat: akkor a fájl hátralevő része.
                let available = file.size - offset - 8
                let bytes = length == 0 || length > available ? available : length
                return Double(bytes) / Double(byteRate)
            }
            offset += 8 + length + (length & 1)
        }
        return nil
    }

    /// FLAC: a STREAMINFO blokk mintavételi gyakorisága (20 bit) és a minták száma (36 bit).
    package static func flac(_ file: Reader) -> Double? {
        let info = file.read(8, 18)
        guard info.count == 18 else { return nil }
        let rate = be(info, 10, 3) >> 4
        let samples = (be(info, 13, 1) & 0x0F) << 32 | be(info, 14, 4)
        guard rate > 0, samples > 0 else { return nil }
        return Double(samples) / Double(rate)
    }

    /// Ogg (Vorbis, Opus): az utolsó lap pozíciója (minták) / a mintavételi gyakoriság az azonosító fejlécből.
    package static func ogg(_ file: Reader) -> Double? {
        let first = file.read(0, 512)
        guard first.count > 27 else { return nil }
        let segments = Int(first[26]), packet = 27 + segments
        var rate = 0.0, skip = 0.0
        if text(first, packet, 7) == "\u{01}vorbis" { rate = Double(le(first, packet + 12, 4)) }
        else if text(first, packet, 8) == "OpusHead" { rate = 48_000; skip = Double(le(first, packet + 10, 2)) }
        guard rate > 0 else { return nil }
        let span = min(file.size, 128 * 1024), tail = file.read(file.size - span, span)
        var at = tail.count - 27
        while at >= 0 {
            if tail[at] == 0x4F, tail[at + 1] == 0x67, tail[at + 2] == 0x67, tail[at + 3] == 0x53 {
                let granule = le(tail, at + 6, 8)
                if granule != UInt64.max, granule > 0 { return (Double(granule) - skip) / rate }
            }
            at -= 1
        }
        return nil
    }

    /// MP4 / M4A: a `moov` → `mvhd` doboz időegysége és hossza (a `moov` a fájl végén is lehet).
    package static func mp4(_ file: Reader) -> Double? {
        func boxes(from start: Int, to end: Int, _ visit: (String, Int, Int) -> Double?) -> Double? {
            var offset = start
            for _ in 0..<256 where offset + 8 <= end {
                let header = file.read(offset, 16)
                guard header.count >= 8 else { return nil }
                var length = Int(be(header, 0, 4)), body = offset + 8
                if length == 1 { length = Int(be(header, 8, 8)); body = offset + 16 }
                if length == 0 { length = end - offset }
                guard length >= 8 else { return nil }
                if let found = visit(text(header, 4, 4), body, offset + length) { return found }
                offset += length
            }
            return nil
        }
        return boxes(from: 0, to: file.size) { type, body, end in
            guard type == "moov" else { return nil }
            return boxes(from: body, to: end) { inner, start, _ in
                guard inner == "mvhd" else { return nil }
                let data = file.read(start, 32)
                let version = data.first ?? 0
                let scale = version == 1 ? be(data, 20, 4) : be(data, 12, 4)
                let length = version == 1 ? be(data, 24, 8) : be(data, 16, 4)
                return scale > 0 ? Double(length) / Double(scale) : nil
            }
        }
    }

    /// Nyers AAC (ADTS): a keretek száma × 1024 minta; nagy fájlnál az első keretek átlagos méretéből becsülve.
    package static func adts(_ file: Reader) -> Double? {
        let rates: [Double] = [96000, 88200, 64000, 48000, 44100, 32000, 24000, 22050, 16000, 12000, 11025, 8000, 7350]
        let span = min(file.size, 4 * 1024 * 1024), data = file.read(0, span)
        var offset = 0, frames = 0, rate = 0.0
        while offset + 7 <= data.count, data[offset] == 0xFF, data[offset + 1] & 0xF6 == 0xF0 {
            let index = Int(data[offset + 2] >> 2 & 0x0F)
            guard index < rates.count else { return nil }
            rate = rates[index]
            let length = Int(data[offset + 3] & 0x03) << 11 | Int(data[offset + 4]) << 3 | Int(data[offset + 5] >> 5)
            guard length > 7 else { break }
            frames += 1
            offset += length
        }
        guard frames > 0, rate > 0, offset > 0 else { return nil }
        let total = file.size > span ? Double(frames) * Double(file.size) / Double(offset) : Double(frames)
        return total * 1024 / rate
    }

    /// MP3: az első keret fejléce; VBR-nél a Xing / Info vagy VBRI fejléc keretszáma, különben a bitrátából (CBR).
    package static func mp3(_ file: Reader) -> Double? {
        var start = 0
        let id3 = file.read(0, 10)
        if text(id3, 0, 3) == "ID3", id3.count == 10 {
            let size = Int(id3[6] & 0x7F) << 21 | Int(id3[7] & 0x7F) << 14 | Int(id3[8] & 0x7F) << 7 | Int(id3[9] & 0x7F)
            start = 10 + size + (id3[5] & 0x10 != 0 ? 10 : 0)
        }
        let data = file.read(start, 64 * 1024)
        var at = 0
        while at + 4 <= data.count, !(data[at] == 0xFF && data[at + 1] & 0xE0 == 0xE0 && data[at + 1] & 0x06 != 0 && data[at + 2] & 0xF0 != 0xF0) { at += 1 }
        guard at + 4 <= data.count else { return nil }
        let version = Int(data[at + 1] >> 3 & 0x03)   // 3: MPEG-1, 2: MPEG-2, 0: MPEG-2.5
        let layer = Int(data[at + 1] >> 1 & 0x03)     // 1: III, 2: II, 3: I
        let bitrateIndex = Int(data[at + 2] >> 4), rateIndex = Int(data[at + 2] >> 2 & 0x03)
        guard version != 1, layer != 0, bitrateIndex > 0, bitrateIndex < 15, rateIndex < 3 else { return nil }
        let mpeg1 = version == 3
        let table: [Int] = switch (mpeg1, layer) {
        case (true, 3): [0, 32, 64, 96, 128, 160, 192, 224, 256, 288, 320, 352, 384, 416, 448]
        case (true, 2): [0, 32, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320, 384]
        case (true, _): [0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320]
        case (false, 3): [0, 32, 48, 56, 64, 80, 96, 112, 128, 144, 160, 176, 192, 224, 256]
        case (false, _): [0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160]
        }
        let rate = Double([44100, 48000, 32000][rateIndex]) / (mpeg1 ? 1 : version == 2 ? 2 : 4)
        let samples = layer == 3 ? 384.0 : layer == 2 || mpeg1 ? 1152 : 576
        let mono = data[at + 3] >> 6 == 3
        let side = mpeg1 ? (mono ? 17 : 32) : (mono ? 9 : 17)
        let xing = at + 4 + side
        if ["Xing", "Info"].contains(text(data, xing, 4)), be(data, xing + 4, 4) & 1 != 0 {
            let frames = be(data, xing + 8, 4)
            if frames > 0 { return Double(frames) * samples / rate }
        }
        if text(data, at + 36, 4) == "VBRI" {
            let frames = be(data, at + 36 + 14, 4)
            if frames > 0 { return Double(frames) * samples / rate }
        }
        let tag = text(file.read(file.size - 128, 3), 0, 3) == "TAG" ? 128 : 0
        let bytes = file.size - start - at - tag
        return Double(bytes) * 8 / Double(table[bitrateIndex] * 1000)
    }
}
