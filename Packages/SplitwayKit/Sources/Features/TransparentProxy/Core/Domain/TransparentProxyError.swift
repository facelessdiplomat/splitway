import TunnelEngine

public enum TransparentProxyError: Error, Sendable, Equatable {
    case notRunning
    case applicationConflict
    case routingModeUnsupported
    case endpointUnresolvable
    case invalidInterface
    case engineFailed(TunnelEngineError)
}
