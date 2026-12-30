import TunnelConfiguration
import TunnelLibrary

public struct ImportPreviewCandidate: Sendable, Equatable {
    public let source: ImportSource
    public let proposedName: TunnelName
    public let uniqueName: TunnelName
    public let profile: TunnelProfile?
    public let endpoint: Endpoint?
    let pendingLogin: PendingOpenVPNLogin?
    public let issues: [ConfigurationIssue]
    public let alreadyImportedAs: TunnelName?

    public var isImportable: Bool {
        profile != nil || requiresCredentials
    }

    public var requiresCredentials: Bool {
        pendingLogin != nil
    }

    public var hasNameConflict: Bool {
        uniqueName != proposedName
    }

    public var errors: [ConfigurationIssue] {
        issues.filter { issue in issue.severity == .error }
    }

    public var warnings: [ConfigurationIssue] {
        issues.filter { issue in issue.severity == .warning }
    }
}
