import AppRouting
import PacketTunnel
import SharedKernel
import TunnelConfiguration
import TunnelEngine

public struct TransparentProxyStarter: Sendable {
    private static let readinessKeepaliveSeconds = 25

    private let engine: any UserspaceNetworkEngine
    private let profileEngine: (any ProfileEngine)?
    private let endpointResolution: ResolveTunnelEndpointsUseCase
    private let pathMTU: any NetworkPathMTUReader

    public init(
        engine: any UserspaceNetworkEngine,
        endpointResolution: ResolveTunnelEndpointsUseCase,
        pathMTU: any NetworkPathMTUReader,
        profileEngine: (any ProfileEngine)? = nil
    ) {
        self.engine = engine
        self.profileEngine = profileEngine
        self.endpointResolution = endpointResolution
        self.pathMTU = pathMTU
    }

    public func start(_ tunnel: ActiveTunnel) async throws(TransparentProxyError) -> TransparentProxyRuntime {
        guard tunnel.routingPolicy.mode.kind == .selectedApplications else { throw .routingModeUnsupported }
        guard case .wireGuard(let configuration) = tunnel.profile else {
            return try await startProfile(tunnel)
        }
        let endpoints: [PublicKey: ResolvedEndpoint]
        do {
            endpoints = try await endpointResolution.allEndpoints(of: configuration)
        } catch {
            throw .endpointUnresolvable
        }
        let plan = TransparentProxyNetworkPlan(
            for: configuration,
            resolvedEndpointAddresses: endpoints.values.map(\.address)
        )
        let decider = try Self.decider(for: tunnel.routingPolicy, plan: plan)
        let carriesIPv6 = configuration.interface.addresses.contains { network in network.address.family == .ipv6 }
        let network = try startNetwork(for: configuration, endpoints: endpoints, carriesIPv6: carriesIPv6)
        keepHandshakesFresh(in: network, for: configuration)
        return TransparentProxyRuntime(
            network: network,
            configuration: configuration,
            plan: plan,
            decider: decider,
            names: HostnameResolutionPolicy(
                tunnelNetworks: plan.includedNetworks,
                resolvesNamesThroughTunnel: !configuration.interface.dns.servers.isEmpty
            ),
            answeredNames: TunnelAnsweredNames(),
            carriesIPv6: carriesIPv6
        )
    }

    public static func decider(
        for policy: RoutingPolicy,
        plan: TransparentProxyNetworkPlan
    ) throws(TransparentProxyError) -> FlowRoutingDecider {
        guard policy.mode.kind == .selectedApplications,
            let snapshot = RoutingPolicySnapshot(policy: policy, tunnelNetworks: plan.includedNetworks)
        else { throw .routingModeUnsupported }
        return FlowRoutingDecider(snapshot: snapshot)
    }

    public func stop(_ runtime: TransparentProxyRuntime) {
        runtime.network.stop()
    }

    public func refreshEndpoints(of runtime: TransparentProxyRuntime) async {
        guard let configuration = runtime.configuration else { return }
        let endpoints = await endpointResolution.reachableEndpoints(of: configuration)
        if let update = UAPIConfigurationEncoder.endpointUpdate(for: configuration, resolvedEndpoints: endpoints) {
            try? runtime.network.apply(update)
        }
        try? runtime.network.bumpSockets()
    }

    private func startProfile(_ tunnel: ActiveTunnel) async throws(TransparentProxyError) -> TransparentProxyRuntime {
        guard let profileEngine else { throw .routingModeUnsupported }
        let connection: any PreparedProfile
        do {
            connection = try await profileEngine.prepare(tunnel.profile)
        } catch {
            throw .engineFailed(error)
        }
        guard !Task.isCancelled, let resolver = connection.interface.dnsServers.first else { throw .invalidInterface }
        let plan = TransparentProxyNetworkPlan(server: connection.server, resolver: resolver)
        let decider = try Self.decider(for: tunnel.routingPolicy, plan: plan)
        do {
            return TransparentProxyRuntime(
                network: try connection.startNetwork(),
                configuration: nil,
                plan: plan,
                decider: decider,
                names: HostnameResolutionPolicy(
                    tunnelNetworks: plan.includedNetworks, resolvesNamesThroughTunnel: true),
                answeredNames: TunnelAnsweredNames(),
                carriesIPv6: connection.interface.addresses.contains { $0.family == .ipv6 }
            )
        } catch {
            throw .engineFailed(error)
        }
    }

    private func keepHandshakesFresh(in network: any RunningUserspaceNetwork, for configuration: TunnelConfiguration) {
        guard let interval = try? PersistentKeepalive(seconds: Self.readinessKeepaliveSeconds),
            let update = UAPIConfigurationEncoder.keepaliveUpdate(for: configuration, interval: interval)
        else { return }
        try? network.apply(update)
    }

    private func startNetwork(
        for configuration: TunnelConfiguration,
        endpoints: [PublicKey: ResolvedEndpoint],
        carriesIPv6: Bool
    ) throws(TransparentProxyError) -> any RunningUserspaceNetwork {
        let interface = UserspaceNetworkInterface(
            addresses: configuration.interface.addresses.map(\.address),
            dnsServers: configuration.interface.dns.servers,
            mtu: try ProxyInterfaceMTU.mtu(
                configured: configuration.interface.mtu,
                pathMTU: pathMTU.currentPathMTU(),
                carriesIPv6: carriesIPv6
            )
        )
        do {
            return try engine.startNetwork(
                configuration: UAPIConfigurationEncoder.encode(configuration, resolvedEndpoints: endpoints),
                interface: interface
            )
        } catch {
            throw .engineFailed(error)
        }
    }
}
