#if os(macOS)
    import AppRouting
    import AppRoutingTestSupport
    import Foundation
    import PacketTunnel
    import SharedKernel
    import Testing
    import TransparentProxy
    import TransparentProxyTestSupport
    import TunnelConfiguration
    import TunnelConfigurationTestSupport
    import TunnelEngine
    import TunnelEngineTestSupport
    import TunnelLibrary

    @Suite
    struct ProxyProfileTests {
        @Test
        func stopDuringHandshakePreventsLateActivation() async throws {
            let entered = AsyncStream<Void>.makeStream()
            let resumed = AsyncStream<Void>.makeStream()
            let engine = try ProxyProfileEngine {
                entered.continuation.finish()
                for await _ in resumed.stream {}
            }
            let environment = TransparentProxyTestEnvironment(profileEngine: engine)
            let profile = try #require(TunnelProfile.parse(ProtocolFixtures.openVPN).profile)
            let tunnel = ActiveTunnel(
                id: TunnelIdentifier(), profile: profile,
                routingPolicy: RoutingPolicy(mode: try TransparentProxyTestEnvironment.selectedBrowser()))
            let start = Task { try await environment.session.start(tunnel) }
            for await _ in entered.stream {}
            await environment.session.stop()
            resumed.continuation.finish()
            await #expect(throws: TransparentProxyError.notRunning) { try await start.value }
            #expect(!environment.session.isRunning)
            #expect(engine.network.state.update { $0.isStopped })
        }

        @Test
        func reservesAssignmentsWhileConnectingAndNeverPublishesACancelledProfile() async throws {
            let entered = AsyncStream<Void>.makeStream()
            let resumed = AsyncStream<Void>.makeStream()
            let engine = try ProxyProfileEngine {
                entered.continuation.finish()
                for await _ in resumed.stream {}
            }
            let group = TransparentProxyGroup { TransparentProxyTestEnvironment(profileEngine: engine).session }
            let profile = try #require(TunnelProfile.parse(ProtocolFixtures.openVPN).profile)
            let browser = try TransparentProxyTestEnvironment.selectedBrowser()
            let tunnel = ActiveTunnel(
                id: TunnelIdentifier(), profile: profile, routingPolicy: RoutingPolicy(mode: browser))
            let start = Task { try await group.add(tunnel) }
            for await _ in entered.stream {}
            let request = try TransparentProxyTestEnvironment.request(
                from: TransparentProxyTestEnvironment.browserProcess)
            let stream = ScriptedStreamFlow()
            #expect(group.handleStream(stream, request: request))
            #expect(stream.state.current.readClosings == [.refused])
            #expect(group.configurations.isEmpty)
            let duplicate = try TransparentProxyTestEnvironment.tunnel(routing: browser)
            await #expect(throws: TransparentProxyError.applicationConflict) { try await group.add(duplicate) }
            try await group.remove(tunnel.id)
            resumed.continuation.finish()
            await #expect(throws: TransparentProxyError.notRunning) { try await start.value }
            #expect(group.configurations.isEmpty)
            #expect(engine.network.state.current.isStopped)
        }

        @Test(arguments: [ProtocolFixtures.openVPN, ProtocolFixtures.outline])
        func preservesAppChoiceAndDNSBeyondWireGuardGracePeriod(text: String) async throws {
            let engine = try ProxyProfileEngine()
            let environment = TransparentProxyTestEnvironment(profileEngine: engine)
            let profile = try #require(TunnelProfile.parse(text).profile)
            let tunnel = ActiveTunnel(
                id: TunnelIdentifier(), profile: profile,
                routingPolicy: RoutingPolicy(mode: try TransparentProxyTestEnvironment.selectedBrowser()))
            let plan = try await environment.session.start(tunnel)
            #expect(plan.excludedNetworks.contains(engine.server))
            #expect(plan.includedNetworks.contains(FlowRoutingFixtures.tunnelAddress))
            let dns = try TransparentProxyTestEnvironment.systemResolver()
            #expect(plan.dnsRedirection.target(for: dns).address == engine.interface.dnsServers.first)
            environment.session.maintain(at: environment.clock.now().addingTimeInterval(600))
            let selected = try TransparentProxyTestEnvironment.request(
                from: TransparentProxyTestEnvironment.browserProcess)
            let direct = try TransparentProxyTestEnvironment.request(from: TransparentProxyTestEnvironment.mailProcess)
            #expect(!environment.session.handleStream(ScriptedStreamFlow(), request: direct))
            #expect(environment.session.handleStream(ScriptedStreamFlow(), request: selected))
            await engine.network.state.wait { $0.connections.count == 1 }
            #expect(environment.engine.startedInterfaces.isEmpty)
            await environment.session.stop()
            #expect(engine.network.state.update { $0.isStopped })
        }
    }

    private struct ProxyProfileEngine: ProfileEngine, PreparedProfile {
        let network = InMemoryUserspaceNetwork()
        let interface: UserspaceNetworkInterface
        let server = IPAddress.ipv4(0xC000_0201)

        let handshake: @Sendable () async -> Void

        init(handshake: @escaping @Sendable () async -> Void = {}) throws {
            self.handshake = handshake
            interface = UserspaceNetworkInterface(
                addresses: [try IPAddress("10.8.0.3")], dnsServers: [try IPAddress("10.8.0.1")], mtu: try MTU(1400))
        }

        func prepare(_ profile: TunnelProfile) async throws(TunnelEngineError) -> any PreparedProfile {
            await handshake()
            return self
        }

        func startDevice(tunnelFileDescriptor: Int32) throws(TunnelEngineError) -> any RunningTunnelInterfaceDevice {
            throw .internalFailure
        }

        func startNetwork() throws(TunnelEngineError) -> any RunningUserspaceNetwork { network }
    }
#endif
