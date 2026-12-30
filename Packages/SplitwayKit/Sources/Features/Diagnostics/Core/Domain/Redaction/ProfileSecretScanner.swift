enum ProfileSecretScanner {
    private static let accessKeyPrefixes = ["ss://", "ssconf://", #"ss:\/\/"#, #"ssconf:\/\/"#].map { Array($0.utf8) }
    private static let inlineBlocks = ["key", "tls-auth", "tls-crypt", "tls-crypt-v2", "auth-user-pass"].map {
        (opening: Array("<\($0)>".utf8), closing: Array("</\($0)>".utf8))
    }

    static func ranges(in bytes: [UInt8]) -> [Range<Int>] {
        var ranges: [Range<Int>] = []
        var index = 0
        while index < bytes.count {
            if let end = endOfSecret(in: bytes, at: index) {
                ranges.append(index..<end)
                index = end
            } else {
                index += 1
            }
        }
        return ranges
    }

    private static func endOfSecret(in bytes: [UInt8], at start: Int) -> Int? {
        let remainder = bytes[start...]
        if ASCIICharacterClass.lowercased(bytes[start]) == UInt8(ascii: "s"),
            accessKeyPrefixes.contains(where: { remainder.starts(with: $0, by: matches) })
        {
            return remainder.firstIndex(where: ASCIICharacterClass.isWhitespace) ?? bytes.count
        }
        guard bytes[start] == UInt8(ascii: "<"),
            let block = inlineBlocks.first(where: { remainder.starts(with: $0.opening, by: matches) })
        else { return nil }
        for index in (start + block.opening.count)..<bytes.count where bytes[index] == UInt8(ascii: "<") {
            if bytes[index...].starts(with: block.closing, by: matches) {
                return index + block.closing.count
            }
        }
        return bytes.count
    }

    private static func matches(_ byte: UInt8, _ expected: UInt8) -> Bool {
        ASCIICharacterClass.lowercased(byte) == expected
    }
}
