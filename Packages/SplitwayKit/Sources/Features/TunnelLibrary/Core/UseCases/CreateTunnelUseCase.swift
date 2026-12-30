import AppRouting
import TunnelConfiguration

public struct CreateTunnelUseCase: Sendable {
    private let persistence: TunnelPersistence

    public init(records: any TunnelRecordRepository, secrets: any TunnelSecretStore) {
        persistence = TunnelPersistence(records: records, secrets: secrets)
    }

    public func execute(
        name: TunnelName,
        configuration: TunnelConfiguration,
        routingPolicy: RoutingPolicy = .default
    ) async throws(TunnelLibraryError) -> Tunnel {
        try await execute(name: name, profile: .wireGuard(configuration), routingPolicy: routingPolicy)
    }

    public func execute(
        name: TunnelName,
        profile: TunnelProfile,
        routingPolicy: RoutingPolicy = .default
    ) async throws(TunnelLibraryError) -> Tunnel {
        let existingRecords = try await persistence.records.loadRecords()
        let tunnel = Tunnel(
            name: UniqueTunnelNameResolver.uniqueName(for: name, takenNames: existingRecords.map(\.name)),
            profile: profile,
            routingPolicy: routingPolicy
        )
        try await persistence.add(tunnel, after: existingRecords)
        return tunnel
    }
}
