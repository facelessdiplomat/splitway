import AppRouting
import TunnelConfiguration
import TunnelLibrary

public enum LiveRoutingChange {
    private static let modesChangingLive: Set<RoutingModeKind> = [.selectedApplications, .selectedServices]

    public static func isPossible(
        from tunnel: Tunnel,
        to profile: TunnelProfile?,
        routedBy policy: RoutingPolicy
    ) -> Bool {
        profile == tunnel.profile
            && tunnel.routingPolicy.mode.kind == policy.mode.kind
            && modesChangingLive.contains(policy.mode.kind)
    }
}
