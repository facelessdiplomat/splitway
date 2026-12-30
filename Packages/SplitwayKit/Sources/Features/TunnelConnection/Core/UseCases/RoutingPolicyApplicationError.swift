public enum RoutingPolicyApplicationError: Error, Sendable, Equatable {
    case providerUnreachable
    case applicationConflict
    case rejected
}
