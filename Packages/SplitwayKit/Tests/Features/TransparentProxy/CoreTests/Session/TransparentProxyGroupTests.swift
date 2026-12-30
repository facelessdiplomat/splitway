import AppRouting
import Foundation
import PacketTunnel
import ProviderMessaging
import SharedKernel
import Synchronization
import Testing
import TransparentProxy
import TransparentProxyTestSupport
import TunnelEngine
import TunnelEngineTestSupport
import TunnelLibrary

@Suite(.timeLimit(.minutes(1)))
struct TransparentProxyGroupTests {
    private typealias Environment = TransparentProxyTestEnvironment

    @Test
    func startsWithBothFamiliesAndOnlyLocalExclusions() throws {
        let plan = TransparentProxyNetworkPlan.forApplicationProfiles
        #expect(plan.includedNetworks == IPNetworkSet([.ipv4DefaultRoute, .ipv6DefaultRoute]))
        #expect(
            plan.excludedNetworks
                == IPNetworkSet(
                    IPNetwork.loopbackNetworks + IPNetwork.linkLocalNetworks + IPNetwork.multicastNetworks))
        #expect(!plan.dnsRedirection.redirectsQueries)
    }

    @Test
    func sendsFlowsToTheSelectedProfileAndStopsThemIndependently() async throws {
        let first = Environment()
        let second = Environment()
        let group = Self.group([first, second])
        let browser = try Environment.tunnel(routing: Environment.selectedBrowser())
        let mail = try Environment.tunnel(routing: Environment.selectedMail())
        try await group.add(browser)
        try await group.add(mail)
        let stream = ScriptedStreamFlow()
        let request = try Environment.request(from: Environment.mailProcess)
        #expect(group.handleStream(stream, request: request))
        await stream.state.wait { $0.isOpened }
        #expect(first.engine.network.state.current.connections.isEmpty)
        #expect(second.engine.network.state.current.connections.count == 1)
        let statistics = RuntimeStatistics(receivedByteCount: 2, transmittedByteCount: 3)
        second.engine.network.state.update { $0.statistics = statistics }
        #expect(try group.runtimeStatistics(for: mail.id) == statistics)
        #expect(try group.runtimeStatistics(for: browser.id) != statistics)
        try await group.remove(mail.id)
        #expect(group.configurations.map(\.tunnelID) == [browser.id])
        #expect(!group.handleStream(ScriptedStreamFlow(), request: request))
        #expect(second.engine.network.state.current.isStopped)
        #expect(!stream.state.current.readClosings.isEmpty)
        #expect(!first.engine.network.state.current.isStopped)
        await group.stop()
        #expect(first.engine.network.state.current.isStopped)
        #expect(group.configurations.isEmpty)
    }

    @Test
    func rejectsConflictsAtStartAndPolicyChangeWithoutReplacingTheExistingOwner() async throws {
        let group = Self.group([Environment(), Environment(), Environment()])
        let browser = try Environment.tunnel(routing: Environment.selectedBrowser())
        let mail = try Environment.tunnel(routing: Environment.selectedMail())
        let duplicate = try Environment.tunnel(routing: Environment.selectedBrowser())
        try await group.add(browser)
        try await group.add(mail)
        await #expect(throws: TransparentProxyError.applicationConflict) { try await group.add(duplicate) }
        #expect(throws: TransparentProxyError.applicationConflict) {
            try group.apply(TunnelProviderConfiguration(tunnelID: mail.id, routingPolicy: browser.routingPolicy))
        }
        #expect(throws: TransparentProxyError.routingModeUnsupported) {
            try group.apply(TunnelProviderConfiguration(tunnelID: mail.id, routingPolicy: .default))
        }
        #expect(group.configurations.map(\.routingPolicy) == [browser.routingPolicy, mail.routingPolicy])
        try await group.remove(browser.id)
        let update = TunnelProviderConfiguration(tunnelID: mail.id, routingPolicy: browser.routingPolicy)
        try group.apply(update)
        #expect(group.configurations == [update])
        #expect(throws: TransparentProxyError.notRunning) { try group.runtimeStatistics(for: browser.id) }
        await group.stop()
    }

    @Test
    func refusesAnotherModeOrDuplicateSessionWithoutInterruptingAnActiveTunnel() async throws {
        let environment = Environment()
        let group = TransparentProxyGroup { environment.session }
        let browser = try Environment.tunnel(routing: Environment.selectedBrowser())
        let invalid = try Environment.tunnel(routing: .allTraffic)
        let mail = try Environment.tunnel(routing: Environment.selectedMail())
        try await group.add(browser)
        await #expect(throws: TransparentProxyError.routingModeUnsupported) { try await group.add(invalid) }
        await #expect(throws: TransparentProxyError.routingModeUnsupported) { try await group.add(browser) }
        await #expect(throws: TransparentProxyError.routingModeUnsupported) { try await group.add(mail) }
        #expect(environment.session.isRunning)
        #expect(group.configurations.map(\.tunnelID) == [browser.id])
        await group.stop()
    }

    @Test
    func explicitSelectionWinsOverTheLauncherEvenWhenThatTunnelIsUnavailable() async throws {
        let launcher = RunningProcess(identifier: Environment.browserProcess.identifier, startTime: 77)
        let ancestry = InMemoryProcessAncestryReader(
            launchers: [Environment.mailProcess.identifier: launcher],
            identities: [launcher: try #require(Environment.identities[Environment.browserProcess])])
        let first = Environment(ancestry: ancestry)
        let second = Environment(ancestry: ancestry)
        let group = Self.group([first, second])
        try await group.add(Environment.tunnel(routing: Environment.selectedBrowser()))
        try await group.add(Environment.tunnel(routing: Environment.selectedMail()))
        second.session.maintain(at: second.clock.now().addingTimeInterval(500))
        let request = try Environment.request(from: Environment.mailProcess)
        let stream = ScriptedStreamFlow()
        #expect(group.handleStream(stream, request: request))
        #expect(stream.state.current.readClosings == [.refused])
        #expect(first.engine.network.state.current.connections.isEmpty)
        await group.stop()
    }

    @Test
    func keepsResolversAndEndpointExclusionsSeparate() async throws {
        let first = Environment()
        let second = Environment()
        let group = Self.group([first, second])
        try await group.add(Environment.tunnel(routing: Environment.selectedBrowser()))
        try await group.add(
            Environment.tunnel(
                routing: Environment.selectedMail(),
                configuration: Environment.tunnelWithItsOwnResolver()))
        let mail = try Environment.dnsQuery(from: Environment.mailProcess)
        let browser = try Environment.dnsQuery(from: Environment.browserProcess)
        let stream = ScriptedStreamFlow()
        let datagrams = ScriptedDatagramFlow()
        #expect(group.handleStream(stream, request: browser))
        #expect(group.handleDatagrams(datagrams, request: mail))
        datagrams.send([ProxiedDatagram(payload: Data([1, 2]), remoteEndpoint: mail.remoteEndpoint)])
        await first.engine.network.state.wait { !$0.connections.isEmpty }
        await second.engine.network.state.wait { !$0.connections.isEmpty }
        let firstTarget = first.engine.network.state.current.connections.first?.destination
        let secondTarget = second.engine.network.state.current.connections.first?.destination
        #expect(firstTarget?.address == IPAddress.ipv4(0x0101_0101))
        #expect(secondTarget == (try Environment.resolverOfTheTunnel()))
        let excluded = ProxiedFlowRequest(
            auditToken: browser.auditToken,
            remoteEndpoint: FlowEndpoint(address: Environment.endpointAddress, port: browser.remoteEndpoint.port),
            remoteHostname: nil)
        #expect(!group.handleStream(ScriptedStreamFlow(), request: excluded))
        #expect(!group.handleDatagrams(ScriptedDatagramFlow(), request: excluded))
        await group.stop()
    }

    @Test
    func refusesExcludedDNSUpstreamsWithoutFallingBackToTheSystemResolver() async throws {
        let environment = Environment()
        let group = Self.group([environment])
        let configuration = try ProxyTestConfigurations.configuration(
            allowedIPs: "0.0.0.0/0", dnsServers: Environment.endpointAddress.description)
        try await group.add(Environment.tunnel(routing: Environment.selectedBrowser(), configuration: configuration))
        let stream = ScriptedStreamFlow()
        let request = try Environment.dnsQuery(from: Environment.browserProcess)
        #expect(group.handleStream(stream, request: request))
        #expect(stream.state.current.readClosings == [.refused])
        #expect(environment.engine.network.state.current.connections.isEmpty)
        await group.stop()
    }

    @Test
    func checksEveryDestinationInAnAcceptedDatagramFlow() async throws {
        let first = Environment()
        let group = Self.group([first])
        let profile = try ProxyTestConfigurations.configuration(allowedIPs: "10.0.0.0/8")
        try await group.add(Environment.tunnel(routing: Environment.selectedBrowser(), configuration: profile))
        let flow = ScriptedDatagramFlow()
        let request = try Environment.request(from: Environment.browserProcess)
        #expect(group.handleDatagrams(flow, request: request))
        flow.send([
            ProxiedDatagram(payload: Data([1]), remoteEndpoint: try Environment.systemResolver()),
            ProxiedDatagram(payload: Data([2]), remoteEndpoint: request.remoteEndpoint),
        ])
        await first.engine.network.state.wait { !$0.connections.isEmpty }
        let destination = first.engine.network.state.current.connections.first?.destination
        #expect(destination?.address == request.remoteEndpoint.address)
        await group.stop()
    }

    private static func group(_ environments: [Environment]) -> TransparentProxyGroup {
        let sessions = Mutex(environments.map(\.session))
        return TransparentProxyGroup {
            sessions.withLock { remaining in
                remaining.isEmpty ? Environment().session : remaining.removeFirst()
            }
        }
    }
}
