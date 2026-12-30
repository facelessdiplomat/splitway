import TunnelConfiguration
import TunnelLibrary

public struct TunnelDraftValidation: Sendable, Equatable {
    public let name: TunnelName?
    public let profile: TunnelProfile?
    public let problems: [TunnelDraftProblem]

    public var configuration: TunnelConfiguration? {
        guard case .wireGuard(let configuration) = profile else { return nil }
        return configuration
    }

    public static func validating(name: String, profile: TunnelProfile?) -> Self {
        var reader = DraftFieldReader()
        let validName = TunnelDraftValidator.validatedName(name, reader: &reader)
        return Self(name: validName, profile: profile, problems: reader.problems)
    }

    public func problems(for field: TunnelDraftField) -> [TunnelDraftProblem] {
        problems.filter { problem in problem.field == field }
    }

    public func problems(for peer: PeerDraftID) -> [TunnelDraftProblem] {
        problems.filter { problem in
            if case .peer(peer, _) = problem.field { true } else { false }
        }
    }
}
