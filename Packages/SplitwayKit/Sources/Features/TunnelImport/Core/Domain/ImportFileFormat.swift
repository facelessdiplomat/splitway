import TunnelConfiguration

public enum ImportFileFormat: Sendable, Equatable {
    case wireGuard
    case openVPN

    func accepts(_ result: TunnelProfileParsingResult) -> Bool {
        switch result.profile {
        case .wireGuard: self == .wireGuard
        case .openVPN: self == .openVPN
        case .outline: false
        case nil: result.loginEndpoint == nil || self == .openVPN
        }
    }
}
