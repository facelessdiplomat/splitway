import AppRouting
import TunnelLibrary

public struct TunnelRow: Identifiable, Sendable, Hashable {
    public let id: TunnelIdentifier
    public let name: String
    public let protocolName: String?
    public let serverEndpoint: String?
    public let status: TunnelRowStatus
    public let routingMode: RoutingModeKind?
    public let routedApplicationNames: [String]
    public let routedServiceNames: [String]

    public var isConnectionActive: Bool {
        status.isActive
    }

    public var canToggleConnection: Bool {
        status != .unavailable
    }

    public var canDuplicate: Bool {
        status != .unavailable
    }

    public var canExport: Bool {
        status != .unavailable
    }
}
