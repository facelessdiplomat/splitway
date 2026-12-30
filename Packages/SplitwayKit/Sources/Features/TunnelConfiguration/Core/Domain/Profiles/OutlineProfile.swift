import Foundation

public struct OutlineProfile: Sendable, Hashable {
    public let text: String
    public let endpoint: Endpoint
    public let cipher: String
    public let password: String
    public let label: String?

    private static let ciphers = ["chacha20-ietf-poly1305", "aes-128-gcm", "aes-192-gcm", "aes-256-gcm"]

    init?(_ text: String) {
        guard text.hasPrefix("ss://"), !text.contains(where: \.isNewline) else { return nil }
        let body = text.dropFirst("ss://".count)
        let location = body.prefix { $0 != "#" }
        let query = location.drop { $0 != "?" }.dropFirst()
        guard !location.contains(where: \.isWhitespace), query.isEmpty || query == "outline=1",
            let (credentials, endpoint) = Self.parseLocation(location.prefix { $0 != "?" }),
            let separator = credentials.firstIndex(of: ":")
        else { return nil }
        let cipher = String(credentials[..<separator])
        let password = String(credentials[credentials.index(after: separator)...])
        guard Self.ciphers.contains(cipher), !password.isEmpty,
            !password.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains)
        else { return nil }
        self.text = text
        self.endpoint = endpoint
        self.cipher = cipher
        self.password = password
        let fragment = body.dropFirst(location.count).dropFirst()
        label = fragment.isEmpty ? nil : String(fragment).removingPercentEncoding
    }

    private static func parseLocation(_ location: Substring) -> (String, Endpoint)? {
        if let separator = location.firstIndex(of: "@") {
            let server = location[location.index(after: separator)...]
            let address = server.hasSuffix("/") ? server.dropLast() : server
            guard let endpoint = try? Endpoint(String(address)),
                let userInfo = String(location[..<separator]).removingPercentEncoding,
                let credentials = userInfo.contains(":") ? userInfo : decode(userInfo)
            else { return nil }
            return (credentials, endpoint)
        }
        guard let decoded = decode(String(location)), let separator = decoded.lastIndex(of: "@"),
            let endpoint = try? Endpoint(String(decoded[decoded.index(after: separator)...]))
        else { return nil }
        return (String(decoded[..<separator]), endpoint)
    }

    private static func decode(_ text: String) -> String? {
        var encoded = text.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        let padding = (4 - encoded.utf8.count % 4) % 4
        encoded += String(repeating: "=", count: padding)
        guard let bytes = Data(base64Encoded: encoded) else { return nil }
        return String(bytes: bytes, encoding: .utf8)
    }
}
