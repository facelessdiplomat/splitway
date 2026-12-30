import ProviderMessaging
import TunnelLibrary

public struct ApplyRoutingPolicyUseCase: Sendable {
    private let messenger: any ProviderMessenger

    private let applications: ApplicationConnections?

    public init(messenger: any ProviderMessenger, applications: ApplicationConnections? = nil) {
        self.applications = applications
        self.messenger = messenger
    }

    public func execute(_ tunnel: Tunnel) async throws(RoutingPolicyApplicationError) {
        if let applications, tunnel.routingPolicy.mode.kind == .selectedApplications {
            try await applications.update(tunnel)
            return
        }
        let response: ProviderResponse
        do {
            response = try await messenger.send(.applyRoutingPolicy(policy: tunnel.routingPolicy))
        } catch {
            throw .providerUnreachable
        }
        if response == .failure(reason: .applicationConflict) { throw .applicationConflict }
        guard response == .routingPolicyApplied else { throw .rejected }
    }
}
