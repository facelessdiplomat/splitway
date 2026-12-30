import TunnelConfiguration

extension TunnelProfile {
    public var protocolName: String {
        switch self {
        case .wireGuard: "WireGuard"
        case .openVPN: "OpenVPN"
        case .outline: "Outline"
        }
    }
}
