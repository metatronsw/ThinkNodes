import Foundation

/// Tömörítetlen (stored) ZIP a megadott fájlokból (az MCP weboldala, a táblázat xlsx exportja). A nevek UTF-8-ak (11-es jelzőbit).
package enum StoredZip {
    private static let table: [UInt32] = (0..<256).map { index in
        var value = UInt32(index)
        for _ in 0..<8 { value = value & 1 == 1 ? 0xEDB8_8320 ^ (value >> 1) : value >> 1 }
        return value
    }

    package static func crc(_ data: Data) -> UInt32 {
        var value: UInt32 = 0xFFFF_FFFF
        for byte in data { value = table[Int((value ^ UInt32(byte)) & 0xFF)] ^ (value >> 8) }
        return value ^ 0xFFFF_FFFF
    }

    package static func archive(_ files: [(path: String, data: Data)]) -> Data {
        var body = Data(), directory = Data()
        func put(_ target: inout Data, _ value: UInt32, _ bytes: Int) {
            for shift in 0..<bytes { target.append(UInt8((value >> (8 * UInt32(shift))) & 0xFF)) }
        }
        for file in files {
            let name = Data(file.path.utf8), sum = crc(file.data), size = UInt32(file.data.count), offset = UInt32(body.count)
            // Közös fejlécrész: verzió, jelzők (UTF-8), módszer (0), idő, dátum (1980-01-01), CRC, méretek, névhossz, extra.
            var shared = Data()
            put(&shared, 20, 2); put(&shared, 0x0800, 2); put(&shared, 0, 2); put(&shared, 0, 2); put(&shared, 33, 2)
            put(&shared, sum, 4); put(&shared, size, 4); put(&shared, size, 4); put(&shared, UInt32(name.count), 2); put(&shared, 0, 2)
            put(&body, 0x0403_4B50, 4); body.append(shared); body.append(name); body.append(file.data)
            put(&directory, 0x0201_4B50, 4); put(&directory, 20, 2); directory.append(shared)
            put(&directory, 0, 2); put(&directory, 0, 2); put(&directory, 0, 2); put(&directory, 0, 4); put(&directory, offset, 4)
            directory.append(name)
        }
        var result = body
        result.append(directory)
        put(&result, 0x0605_4B50, 4); put(&result, 0, 2); put(&result, 0, 2)
        put(&result, UInt32(files.count), 2); put(&result, UInt32(files.count), 2)
        put(&result, UInt32(directory.count), 4); put(&result, UInt32(body.count), 4); put(&result, 0, 2)
        return result
    }
}
