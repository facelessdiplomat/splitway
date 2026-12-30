import AppRouting
import TunnelConfiguration

public struct UpdateTunnelUseCase: Sendable {
    private let persistence: TunnelPersistence

    public init(records: any TunnelRecordRepository, secrets: any TunnelSecretStore) {
        persistence = TunnelPersistence(records: records, secrets: secrets)
    }

    public func execute(
        id: TunnelIdentifier,
        configuration: TunnelConfiguration,
        routingPolicy: RoutingPolicy
    ) async throws(TunnelLibraryError) -> Tunnel {
        try await execute(id: id, profile: .wireGuard(configuration), routingPolicy: routingPolicy)
    }

    public func execute(
        id: TunnelIdentifier,
        profile: TunnelProfile,
        routingPolicy: RoutingPolicy,
        name proposedName: TunnelName? = nil
    ) async throws(TunnelLibraryError) -> Tunnel {
        var records = try await persistence.records.loadRecords()
        let index = try TunnelRecordAccess.index(of: id, in: records)
        let name =
            proposedName.map { proposed in
                let otherNames = records.indices.filter { $0 != index }.map { records[$0].name }
                return UniqueTunnelNameResolver.uniqueName(for: proposed, takenNames: otherNames)
            } ?? records[index].name
        let updatedTunnel = Tunnel(
            id: id,
            name: name,
            profile: profile,
            routingPolicy: routingPolicy
        )
        let previousText = try? await persistence.configurationText(for: id)
        try await persistence.saveConfigurationText(profile.text, for: id)
        records[index] = TunnelRecord(updatedTunnel)
        do {
            try await persistence.records.saveRecords(records)
        } catch {
            await persistence.restoreConfigurationText(previousText, for: id)
            throw error
        }
        return updatedTunnel
    }
}
