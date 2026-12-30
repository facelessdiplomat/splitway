public struct TunnelProfileParsingResult: Sendable {
    public let profile: TunnelProfile?
    public let issues: [ConfigurationIssue]

    public let loginEndpoint: Endpoint?

    init(profile: TunnelProfile?, issues: [ConfigurationIssue], loginEndpoint: Endpoint? = nil) {
        self.profile = profile
        self.issues = issues
        self.loginEndpoint = loginEndpoint
    }

    static func failure(_ kind: ConfigurationIssueKind, line: Int? = nil) -> Self {
        Self(profile: nil, issues: [ConfigurationIssue(line: line, kind: kind)])
    }
}
