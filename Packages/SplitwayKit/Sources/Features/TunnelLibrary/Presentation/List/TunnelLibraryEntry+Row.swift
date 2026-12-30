import AppRouting
import TunnelConfiguration
import TunnelConfigurationPresentation
import TunnelConnection
import TunnelLibrary

extension TunnelLibraryEntry {
    func row(
        in slot: SlotState,
        isActivating: Bool,
        naming serviceNames: [ServiceIdentifier: String]
    ) -> TunnelRow {
        switch self {
        case .readable(let tunnel):
            TunnelRow(
                id: tunnel.id,
                name: tunnel.name.description,
                protocolName: tunnel.profile.protocolName,
                serverEndpoint: tunnel.profile.serverEndpoint,
                status: status(of: tunnel.id, in: slot, isActivating: isActivating),
                routingMode: tunnel.routingPolicy.mode.kind,
                routedApplicationNames: tunnel.routingPolicy.mode.routedApplicationNames,
                routedServiceNames: tunnel.routingPolicy.mode.routedServiceNames(naming: serviceNames)
            )
        case .unreadable(let record):
            TunnelRow(
                id: record.id,
                name: record.name.description,
                protocolName: nil,
                serverEndpoint: nil,
                status: .unavailable,
                routingMode: nil,
                routedApplicationNames: [],
                routedServiceNames: []
            )
        }
    }

    private func status(
        of id: TunnelIdentifier,
        in slot: SlotState,
        isActivating: Bool
    ) -> TunnelRowStatus {
        let connection = slot.connectionState(of: id)
        guard isActivating, !connection.isActive else { return TunnelRowStatus(connection) }
        return .connecting
    }
}

extension TunnelProfile {
    fileprivate var serverEndpoint: String? {
        switch self {
        case .wireGuard: nil
        case .openVPN, .outline: endpoint?.description
        }
    }
}
