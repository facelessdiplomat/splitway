import AppRouting
import TunnelConfiguration

public struct Tunnel: Sendable, Hashable, Identifiable {
    public let id: TunnelIdentifier
    public let name: TunnelName
    public let profile: TunnelProfile
    public let routingPolicy: RoutingPolicy

    public init(
        id: TunnelIdentifier = TunnelIdentifier(),
        name: TunnelName,
        configuration: TunnelConfiguration,
        routingPolicy: RoutingPolicy = .default
    ) {
        self.init(id: id, name: name, profile: .wireGuard(configuration), routingPolicy: routingPolicy)
    }

    public init(
        id: TunnelIdentifier = TunnelIdentifier(),
        name: TunnelName,
        profile: TunnelProfile,
        routingPolicy: RoutingPolicy = .default
    ) {
        self.id = id
        self.name = name
        self.profile = profile
        self.routingPolicy = routingPolicy
    }

    public func renamed(to name: TunnelName) -> Tunnel {
        Tunnel(id: id, name: name, profile: profile, routingPolicy: routingPolicy)
    }

    public func reconfigured(with configuration: TunnelConfiguration) -> Tunnel {
        Tunnel(id: id, name: name, configuration: configuration, routingPolicy: routingPolicy)
    }

    public func routed(by routingPolicy: RoutingPolicy) -> Tunnel {
        Tunnel(id: id, name: name, profile: profile, routingPolicy: routingPolicy)
    }
}
