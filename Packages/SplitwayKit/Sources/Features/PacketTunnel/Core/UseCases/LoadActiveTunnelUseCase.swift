import ProviderMessaging
import TunnelConfiguration
import TunnelLibrary

public struct LoadActiveTunnelUseCase: Sendable {
    private let secrets: any TunnelSecretStore

    public init(secrets: any TunnelSecretStore) {
        self.secrets = secrets
    }

    public nonisolated(nonsending) func execute(
        providerConfiguration: [String: Any]?
    ) async throws(PacketTunnelError) -> ActiveTunnel {
        guard let slot = try? TunnelProviderConfigurationCodec.configuration(from: providerConfiguration) else {
            throw .configurationUnavailable
        }
        return try await execute(configuration: slot)
    }

    public func execute(
        configuration slot: TunnelProviderConfiguration
    ) async throws(PacketTunnelError) -> ActiveTunnel {
        guard let text = try? await secrets.loadConfigurationText(for: slot.tunnelID),
            let profile = TunnelProfile.parse(text).profile
        else {
            throw .configurationUnavailable
        }
        return ActiveTunnel(id: slot.tunnelID, profile: profile, routingPolicy: slot.routingPolicy)
    }
}
