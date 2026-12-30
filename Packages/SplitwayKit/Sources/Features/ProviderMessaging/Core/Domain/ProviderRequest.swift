import AppRouting
import TunnelLibrary

public enum ProviderRequest: Sendable, Hashable, Codable {
    case runtimeStatistics
    case applyRoutingPolicy(policy: RoutingPolicy)
    case healthCheck
    case activeProfiles
    case addProfile(TunnelProviderConfiguration)
    case removeProfile(TunnelIdentifier)
    case updateProfile(TunnelProviderConfiguration)
    case profileStatistics(TunnelIdentifier)
}
