import Foundation

public enum TunnelProfile: Sendable, Hashable {
    case wireGuard(TunnelConfiguration)
    case openVPN(OpenVPNProfile)
    case outline(OutlineProfile)

    public var text: String {
        switch self {
        case .wireGuard(let configuration): WgQuickConfigurationSerializer.serialize(configuration)
        case .openVPN(let profile): profile.text
        case .outline(let profile): profile.text
        }
    }

    public var endpoint: Endpoint? {
        switch self {
        case .wireGuard(let configuration): configuration.peers.lazy.compactMap(\.endpoint).first
        case .openVPN(let profile): profile.endpoint
        case .outline(let profile): profile.endpoint
        }
    }

    public var fileExtension: String {
        switch self {
        case .wireGuard: "conf"
        case .openVPN: "ovpn"
        case .outline: "ss"
        }
    }

    public static var fileExtensions: [String] {
        #if os(macOS)
            ["conf", "ovpn", "ss"]
        #else
            ["conf"]
        #endif
    }

    public static func parse(_ text: String) -> TunnelProfileParsingResult {
        guard text.utf8.count <= WgQuickConfigurationParser.maximumConfigurationSize else {
            return .failure(.configurationTooLarge)
        }
        #if os(macOS)
            let input = text.hasPrefix("\u{feff}") ? String(text.dropFirst()) : text
            let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.hasPrefix("ss://") || trimmed.hasPrefix("ssconf://") {
                guard let profile = OutlineProfile(trimmed) else { return .failure(.invalidOutlineKey) }
                return TunnelProfileParsingResult(profile: .outline(profile), issues: [])
            }
            if OpenVPNProfileParser.recognizes(input) {
                return OpenVPNProfileParser(input).result
            }
        #endif
        let result = WgQuickConfigurationParser.parse(text)
        return TunnelProfileParsingResult(profile: result.configuration.map(Self.wireGuard), issues: result.issues)
    }
}
