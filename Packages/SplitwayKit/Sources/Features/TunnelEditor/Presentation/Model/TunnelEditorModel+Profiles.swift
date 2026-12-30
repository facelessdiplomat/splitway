import TunnelConfiguration
import TunnelConfigurationPresentation

extension TunnelEditorModel {
    public var usesWireGuardForm: Bool {
        draft.textProfile == nil
    }

    public var protocolName: String? {
        switch mode {
        case .form: draft.textProfile?.protocolName ?? "WireGuard"
        case .text: validation.profile?.protocolName
        }
    }

    public var serverEndpoint: String? {
        draft.textProfile?.endpoint?.description
    }

    public var canShowForm: Bool {
        guard mode == .text, validation.profile == nil else { return true }
        return textIssues.allSatisfy { issue in
            switch issue.kind {
            case .invalidValue, .missingPrivateKey, .missingPeerPublicKey, .duplicatePeerPublicKey: true
            default: issue.severity == .warning
            }
        }
    }

    #if os(macOS)
        public var canEnterOpenVPNLogin: Bool {
            if case .openVPN(let profile) = validation.profile {
                return profile.hasCredentials
            }
            return mode == .text && textIssues.contains { issue in issue.kind == .missingOpenVPNLogin }
        }

        public func updateOpenVPNLogin(username: String, password: String) -> Bool {
            guard canEnterOpenVPNLogin,
                let text = OpenVPNProfile.replacingCredentials(
                    in: mode == .text ? rawText : draft.text, username: username, password: password)
            else { return false }
            replaceForm(with: text)
            return true
        }
    #endif
}
