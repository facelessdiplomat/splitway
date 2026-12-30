import TunnelConfiguration
import TunnelEngine

public struct PreparedTunnelStart: Sendable {
    let routing: TunnelRouting
    let connection: Connection

    enum Connection: Sendable {
        case wireGuard(TunnelConfiguration, [PublicKey: ResolvedEndpoint])
        case profile(any PreparedProfile)
    }

    public var networkPlan: TunnelNetworkPlan {
        routing.networkPlan
    }
}
