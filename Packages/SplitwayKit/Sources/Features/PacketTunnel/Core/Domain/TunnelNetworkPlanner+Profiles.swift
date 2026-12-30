import SharedKernel
import TunnelEngine

extension TunnelNetworkPlanner {
    static func plan(for interface: UserspaceNetworkInterface) throws(PacketTunnelError) -> TunnelNetworkPlan {
        let addresses = interface.addresses.map(IPNetwork.init(host:))
        let ipv4 = addresses.filter { $0.family == .ipv4 }
        let ipv6 = addresses.filter { $0.family == .ipv6 }
        guard !ipv4.isEmpty, !interface.dnsServers.isEmpty else { throw .configurationUnavailable }
        return TunnelNetworkPlan(
            ipv4: TunnelAddressFamilyPlan(addresses: ipv4, includedRoutes: [.ipv4DefaultRoute]),
            ipv6: TunnelAddressFamilyPlan(
                addresses: ipv6.isEmpty ? [IPv6LeakProtection.placeholderInterfaceAddress] : ipv6,
                includedRoutes: ipv6.isEmpty ? [IPv6LeakProtection.blockedNetwork] : [.ipv6DefaultRoute]
            ),
            dns: TunnelDNSPlan(servers: interface.dnsServers, searchDomains: [], scope: .allDomains),
            mtu: .fixed(interface.mtu)
        )
    }
}
