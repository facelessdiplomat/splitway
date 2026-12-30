import DNSProxy
import SharedKernel
import TunnelConfiguration

public struct DNSQueryRedirection: Sendable, Hashable {
    private static let dnsPort: UInt16 = 53

    private let resolver: IPAddress?

    public init(for configuration: TunnelConfiguration) {
        resolver = DNSUpstreamSelection(for: configuration)?.servers.first
    }

    init(resolver: IPAddress?) {
        self.resolver = resolver
    }

    public var redirectsQueries: Bool {
        resolver != nil
    }

    public static func isQuery(to endpoint: FlowEndpoint) -> Bool {
        endpoint.port.value == dnsPort
    }

    public func target(for endpoint: FlowEndpoint) -> FlowEndpoint {
        guard let resolver, Self.isQuery(to: endpoint) else { return endpoint }
        return FlowEndpoint(address: resolver, port: endpoint.port)
    }
}
