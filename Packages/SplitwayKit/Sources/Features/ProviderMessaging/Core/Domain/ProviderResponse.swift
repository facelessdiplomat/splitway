import TunnelEngine

public enum ProviderResponse: Sendable, Hashable, Codable {
    case runtimeStatistics(statistics: RuntimeStatistics)
    case routingPolicyApplied
    case profiles([TunnelProviderConfiguration])
    case health(isTunnelRunning: Bool)
    case failure(reason: ProviderFailure)
}
