import AppRouting
import TunnelConfiguration
import TunnelLibrary

public struct ActiveTunnel: Sendable, Hashable {
    public let id: TunnelIdentifier
    public let profile: TunnelProfile
    public let routingPolicy: RoutingPolicy

    public init(id: TunnelIdentifier, configuration: TunnelConfiguration, routingPolicy: RoutingPolicy) {
        self.init(id: id, profile: .wireGuard(configuration), routingPolicy: routingPolicy)
    }

    public init(id: TunnelIdentifier, profile: TunnelProfile, routingPolicy: RoutingPolicy) {
        self.id = id
        self.profile = profile
        self.routingPolicy = routingPolicy
    }
}
