#if os(macOS)
    import AppRouting
    import PacketTunnel
    import SharedKernel
    import Testing
    import TunnelConfiguration
    import TunnelConfigurationTestSupport
    import TunnelEngine

    @Suite
    struct PacketProfileTests {
        @Test(arguments: [ProtocolFixtures.openVPN, ProtocolFixtures.outline])
        func attachesAfterPlanningWithNegotiatedAddressAndDNS(text: String) async throws {
            let profile = try #require(TunnelProfile.parse(text).profile)
            let engine = try PacketProfileEngine()
            let session = PacketTunnelSession(
                engine: engine.device,
                interfaceLocator: FakeTunnelInterfaceLocator(log: engine.log, descriptor: 35),
                endpointResolver: FakeEndpointResolver(log: engine.log),
                pathMonitor: SilentNetworkPathMonitor(),
                routingPlanner: PlanTunnelRoutingUseCase(),
                profileEngine: engine
            )
            let start = try await session.prepareStart(profile: profile, routedBy: .default)
            #expect(engine.log.events.isEmpty)
            #expect(start.networkPlan.ipv4?.addresses.first?.address == engine.interface.addresses.first)
            #expect(start.networkPlan.ipv4?.includedRoutes == [.ipv4DefaultRoute])
            #expect(start.networkPlan.ipv6?.includedRoutes == [IPv6LeakProtection.blockedNetwork])
            #expect(start.networkPlan.dns?.servers == engine.interface.dnsServers)
            try await session.completeStart(start)
            await session.stop()
            #expect(engine.log.events == [.locatedInterface, .startedDevice(descriptor: 35), .stoppedDevice])
            #expect(engine.device.receivedConfigurations.isEmpty)
        }
    }

    private struct PacketProfileEngine: ProfileEngine, PreparedProfile {
        let log: SessionEventLog
        let device: FakeWireGuardDevice
        let interface: UserspaceNetworkInterface
        let server = IPAddress.ipv4(0xC000_0201)

        init() throws {
            log = SessionEventLog()
            device = FakeWireGuardDevice(log: log, startFailure: nil, serviceRoutingFailure: nil)
            interface = UserspaceNetworkInterface(
                addresses: [try IPAddress("10.8.0.3")], dnsServers: [try IPAddress("10.8.0.1")], mtu: try MTU(1400))
        }

        func prepare(_ profile: TunnelProfile) async throws(TunnelEngineError) -> any PreparedProfile { self }

        func startDevice(tunnelFileDescriptor: Int32) throws(TunnelEngineError) -> any RunningTunnelInterfaceDevice {
            log.record(.startedDevice(descriptor: tunnelFileDescriptor))
            return device
        }

        func startNetwork() throws(TunnelEngineError) -> any RunningUserspaceNetwork {
            throw .internalFailure
        }
    }
#endif
