public struct OpenVPNProfile: Sendable, Hashable {
    public let text: String
    public let endpoint: Endpoint
    public let hasCredentials: Bool

    public static func requiresCredentials(in text: String) -> Bool {
        guard text.utf8.count <= WgQuickConfigurationParser.maximumConfigurationSize else { return false }
        return OpenVPNProfileParser(text).requiresCredentials
    }

    public static func replacingCredentials(in text: String, username: String, password: String) -> String? {
        guard text.utf8.count <= WgQuickConfigurationParser.maximumConfigurationSize else { return nil }
        return OpenVPNProfileParser(text).replacingCredentials(username: username, password: password)
    }
}
