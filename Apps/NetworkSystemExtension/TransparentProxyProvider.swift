import Network
@preconcurrency import NetworkExtension
import PacketTunnel
import ProviderMessaging
import TransparentProxy
import TransparentProxyInfrastructure

final class TransparentProxyProvider: NETransparentProxyProvider, NEAppProxyUDPFlowHandling {
    private let composition = TransparentProxyComposition()

    override nonisolated(nonsending) func startProxy(options: [String: Any]? = nil) async throws {
        do {
            try await startSession()
        } catch {
            await composition.handler.stop()
            composition.log.record(.error, "Transparent proxy failed to start: \(error)")
            if case TransparentProxyError.engineFailed(let failure) = error,
                let reason = TunnelStopReason(packetTunnelError: .engineFailed(failure))
            {
                throw reason.error
            }
            throw error
        }
    }

    override nonisolated(nonsending) func stopProxy(with reason: NEProviderStopReason) async {
        composition.log.record(.info, "Transparent proxy stopped by the system, reason \(reason.rawValue)")
        await composition.handler.stop()
    }

    override nonisolated(nonsending) func handleAppMessage(_ messageData: Data) async -> Data? {
        await composition.messageDispatcher.response(to: messageData)
    }

    override func handleNewFlow(_ flow: NEAppProxyFlow) -> Bool {
        guard let streamFlow = flow as? NEAppProxyTCPFlow, let request = ProxiedFlowRequest(streamFlow) else {
            return false
        }
        return composition.group.handleStream(AppProxyStreamFlow(streamFlow), request: request)
    }

    func handleNewUDPFlow(_ flow: NEAppProxyUDPFlow, initialRemoteFlowEndpoint remoteEndpoint: Network.NWEndpoint)
        -> Bool
    {
        guard let request = ProxiedFlowRequest(flow, initialRemoteEndpoint: remoteEndpoint) else { return false }
        return composition.group.handleDatagrams(AppProxyDatagramFlow(flow), request: request)
    }

    private nonisolated(nonsending) func startSession() async throws {
        let tunnelProtocol = protocolConfiguration as? NETunnelProviderProtocol
        guard
            let configuration = try? TunnelProviderConfigurationCodec.configuration(
                from: tunnelProtocol?.providerConfiguration
            )
        else { throw TunnelStopReason.configurationUnavailable.error }
        try await composition.handler.start(configuration: configuration)
        try await setTunnelNetworkSettings(TransparentProxyNetworkSettingsMapper.settings(for: .forApplicationProfiles))
        composition.log.record(.info, "Transparent proxy started")
    }
}
