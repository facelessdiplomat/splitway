import PacketTunnel
import SharedKernel
import TunnelConfiguration

public struct TransparentProxyNetworkPlan: Sendable, Hashable {
    private static let localDestinations = IPNetworkSet(
        IPNetwork.loopbackNetworks + IPNetwork.linkLocalNetworks + IPNetwork.multicastNetworks
    )

    public static let forApplicationProfiles = TransparentProxyNetworkPlan()

    public let includedNetworks: IPNetworkSet
    public let excludedNetworks: IPNetworkSet
    public let dnsRedirection: DNSQueryRedirection

    public init(for configuration: TunnelConfiguration, resolvedEndpointAddresses: [IPAddress]) {
        let allowedNetworks = IPNetworkSet(configuration.peers.flatMap(\.allowedIPs.networks))
        let endpointAddresses = configuration.peers.compactMap(Self.literalEndpointAddress) + resolvedEndpointAddresses
        includedNetworks = IPv6LeakProtection.applying(to: allowedNetworks)
        excludedNetworks = Self.localDestinations.union(IPNetworkSet(endpointAddresses.map(IPNetwork.init(host:))))
        dnsRedirection = DNSQueryRedirection(for: configuration)
    }

    private init() {
        includedNetworks = IPNetworkSet([.ipv4DefaultRoute, .ipv6DefaultRoute])
        excludedNetworks = Self.localDestinations
        dnsRedirection = DNSQueryRedirection(resolver: nil)
    }

    init(server: IPAddress, resolver: IPAddress) {
        includedNetworks = IPNetworkSet([.ipv4DefaultRoute, .ipv6DefaultRoute])
        excludedNetworks = Self.localDestinations.union(IPNetworkSet([IPNetwork(host: server)]))
        dnsRedirection = DNSQueryRedirection(resolver: resolver)
    }

    func allows(_ address: IPAddress) -> Bool {
        includedNetworks.contains(address) && !excludedNetworks.contains(address)
    }

    private static func literalEndpointAddress(of peer: PeerConfiguration) -> IPAddress? {
        guard case .address(let address) = peer.endpoint?.host else { return nil }
        return address
    }
}
