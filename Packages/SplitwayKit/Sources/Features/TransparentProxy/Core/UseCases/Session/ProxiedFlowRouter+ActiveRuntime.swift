import AppRouting
import TunnelEngine

extension ProxiedFlowRouter {
    struct ActiveRuntime: Sendable {
        let runtime: TransparentProxyRuntime
        let decider: FlowRoutingDecider
        let readiness: TunnelReadiness
        let generation: Int

        func decision(
            for request: ProxiedFlowRequest,
            source: SourceApplication,
            target: FlowEndpoint,
            transport: FlowTransport
        ) -> FlowRouteDecision {
            let excluded = runtime.plan.excludedNetworks
            guard !excluded.contains(request.remoteEndpoint.address) else { return .direct }
            let flow = FlowDescriptor(
                source: source,
                destination: .address(target.address),
                port: target.port.value,
                transport: transport
            )
            let route = decider.decision(for: flow, tunnel: readiness)
            if route == .tunnel, request.remoteEndpoint != target, excluded.contains(target.address) { return .block }
            return route
        }

        func datagramDestination(for endpoint: FlowEndpoint) -> UserspaceNetworkDestination? {
            let destination = runtime.plan.dnsRedirection.target(for: endpoint)
            guard !runtime.plan.excludedNetworks.contains(endpoint.address),
                runtime.plan.allows(destination.address),
                destination.address.family != .ipv6 || runtime.carriesIPv6
            else { return nil }
            return UserspaceNetworkDestination(address: destination.address, port: destination.port)
        }
    }
}
