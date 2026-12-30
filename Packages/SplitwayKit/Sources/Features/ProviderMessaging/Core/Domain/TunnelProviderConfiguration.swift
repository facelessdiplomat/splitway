import AppRouting
import Foundation
import TunnelLibrary

public struct TunnelProviderConfiguration: Sendable, Hashable, Codable {
    public let tunnelID: TunnelIdentifier
    public let routingPolicy: RoutingPolicy
    public let activationID: UUID?

    public init(tunnelID: TunnelIdentifier, routingPolicy: RoutingPolicy, activationID: UUID? = nil) {
        self.tunnelID = tunnelID
        self.routingPolicy = routingPolicy
        self.activationID = activationID
    }
}
