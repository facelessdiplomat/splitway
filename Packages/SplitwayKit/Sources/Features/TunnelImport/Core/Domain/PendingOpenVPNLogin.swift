import TunnelConfiguration

struct PendingOpenVPNLogin: Sendable, Equatable, CustomReflectable, CustomStringConvertible {
    let text: String

    var description: String {
        "PendingOpenVPNLogin(redacted)"
    }

    var customMirror: Mirror {
        Mirror(self, children: [])
    }

    func profile(username: String, password: String) -> TunnelProfile? {
        guard let filled = OpenVPNProfile.replacingCredentials(in: text, username: username, password: password)
        else { return nil }
        return TunnelProfile.parse(filled).profile
    }
}
