import AppRouting
import Foundation
import ProviderMessaging
import Testing
import TunnelConnection
import TunnelConnectionTestSupport
import TunnelLibrary

@Suite
struct ConcurrentProfileTests {
    private let primary: Tunnel
    private let browser: Tunnel
    private let chat: Tunnel
    private let packet: FakeSystemTunnelController
    private let proxy: FakeSystemTunnelController
    private let messenger: ProfileGroupMessenger
    private let applications: ApplicationConnections
    private let coordinator: ConnectionCoordinator

    init() throws {
        primary = try ConnectionTestTunnels.named("Primary")
        browser = try Self.application("Browser")
        chat = try Self.application("Chat")
        packet = FakeSystemTunnelController(installed: primary.id, status: .connected(since: .distantPast))
        proxy = FakeSystemTunnelController(installed: browser.id, status: .connected(since: .distantPast))
        messenger = ProfileGroupMessenger(profiles: [Self.configuration(browser)])
        applications = ApplicationConnections(controller: proxy, messenger: messenger)
        coordinator = ConnectionCoordinator(controller: packet, applications: applications)
    }

    @Test
    func enablingFirstAppDoesNotStopTheDefaultRoute() async throws {
        let idle = FakeSystemTunnelController()
        let apps = ApplicationConnections(controller: idle, messenger: messenger)
        let coordinator = ConnectionCoordinator(controller: packet, applications: apps)
        try await coordinator.activate(chat)
        #expect(await packet.operations.isEmpty)
        #expect(await idle.operations == [.install(chat.id), .start])
    }

    @Test
    func addingAnAppLeavesBothProvidersConnectedAndSurvivesANewReader() async throws {
        try await coordinator.activate(chat)
        try await coordinator.activate(chat)
        let fresh = ApplicationConnections(controller: proxy, messenger: messenger)
        let state = await ReadSlotStateUseCase(controller: packet, applications: fresh).execute()
        for tunnel in [primary, browser, chat] {
            #expect(state.connectionState(of: tunnel.id).isActive)
        }
        #expect(await packet.operations.isEmpty)
        #expect(await proxy.operations.isEmpty)
        #expect(await messenger.requests.filter { $0 == .addProfile(Self.configuration(chat)) }.count == 1)
    }

    @Test
    func observationIncludesLiveMembershipChangesWithoutASystemReconnect() async throws {
        let stream = ObserveConnectionStateUseCase(controller: packet, applications: applications).execute()
        var iterator = stream.makeAsyncIterator()
        packet.emit(.connected(since: .distantPast))
        proxy.emit(.connected(since: .distantPast))
        let first = await iterator.next()
        #expect(first?.connectionState(of: browser.id).isActive == true)
        #expect(first?.connectionState(of: primary.id).isActive == true)
        try await coordinator.activate(chat)
        let joined = await iterator.next()
        #expect(joined?.connectionState(of: chat.id).isActive == true)
        try await coordinator.deactivate(browser.id)
        let left = await iterator.next()
        #expect(left?.connectionState(of: browser.id).isActive == false)
        #expect(left?.connectionState(of: chat.id).isActive == true)
        #expect(left?.connectionState(of: primary.id).isActive == true)
    }

    @Test
    @MainActor
    func cancellingAnAppWhileItInstallsNeverStartsItOrStopsThePrimary() async throws {
        let idle = FakeSystemTunnelController()
        let apps = ApplicationConnections(controller: idle, messenger: messenger)
        let coordinator = ConnectionCoordinator(controller: packet, applications: apps)
        await idle.holdNextInstall()
        let connecting = Task { try await coordinator.activate(browser) }
        await idle.waitUntilInstallIsHeld()
        let cancellation = Task { try await coordinator.deactivate(browser.id) }
        await Task.yield()
        await idle.releaseHeldInstall()
        try await connecting.value
        try await cancellation.value
        #expect(await idle.operations == [.install(browser.id)])
        #expect(await packet.operations.isEmpty)
    }

    @Test
    func changingPrimaryOnlyReplacesThePacketTunnel() async throws {
        let other = try ConnectionTestTunnels.named("New")
        try await coordinator.activate(other)
        #expect(await packet.operations == [.stop, .install(other.id), .start])
        #expect(await proxy.operations.isEmpty)
        #expect(await messenger.requests.isEmpty)
    }

    @Test
    func disconnectingTheFirstMemberPreservesTheSecondAndPrimary() async throws {
        try await coordinator.activate(chat)
        try await DeactivateTunnelUseCase(coordinator: coordinator).execute(browser.id)
        let activity = ConnectionActivityProbe(controller: packet, coordinator: coordinator)
        #expect(await activity.isActive(chat.id))
        #expect(await activity.isActive(primary.id))
        #expect(await !activity.isActive(browser.id))
        #expect(await proxy.operations.isEmpty)
        try await activity.stop(chat.id)
        #expect(await proxy.operations == [.stop])
        #expect(await packet.operations.isEmpty)
    }

    @Test
    func disconnectingPrimaryPreservesPerAppRoutes() async throws {
        try await DeactivateTunnelUseCase(coordinator: coordinator).execute(primary.id)
        #expect(await packet.operations == [.stop])
        #expect(await proxy.operations.isEmpty)
        let state = await ReadSlotStateUseCase(controller: packet, applications: applications).execute()
        #expect(state.connectionState(of: browser.id).isActive)
        #expect(!state.connectionState(of: primary.id).isActive)
    }
}

extension ConcurrentProfileTests {
    @Test
    func aLostAddReplyIsRecoveredByCheckingTheRunningProfiles() async throws {
        await messenger.dropNextMutationReply()
        try await coordinator.activate(chat)
        let activity = ConnectionActivityProbe(controller: packet, coordinator: coordinator)
        #expect(await activity.isActive(chat.id))
        #expect(await proxy.operations.isEmpty)
    }

    @Test
    func aLostLastRemovalReplyStillStopsTheEmptyProxy() async throws {
        await messenger.dropNextMutationReply()
        try await coordinator.deactivate(browser.id)
        #expect(await proxy.operations == [.stop])
        #expect(await packet.operations.isEmpty)
    }

    @Test
    func aConnectedButEmptyProxyGetsAFreshActivation() async throws {
        let empty = ProfileGroupMessenger(profiles: [])
        let apps = ApplicationConnections(controller: proxy, messenger: empty)
        try await ConnectionCoordinator(controller: packet, applications: apps).activate(chat)
        #expect(await proxy.operations == [.stop, .install(chat.id), .start])
        #expect(await packet.operations.isEmpty)
    }

    @Test
    func secondAppWaitsForFirstConnectionAndKeepsItsSlot() async throws {
        let starting = FakeSystemTunnelController(installed: browser.id, status: .connecting)
        let apps = ApplicationConnections(controller: starting, messenger: messenger)
        starting.emit(.connecting, .connected(since: .distantPast))
        try await ConnectionCoordinator(controller: packet, applications: apps).activate(chat)
        #expect(await starting.operations.isEmpty)
        #expect(await messenger.requests == [.activeProfiles, .addProfile(Self.configuration(chat))])
        #expect(await packet.operations.isEmpty)
    }

    @Test
    func anotherTunnelCannotBeDeletedWhenTheExtensionFailsToReportMembership() async {
        let unavailable = RecordingProviderMessenger(outcome: .failure(.noResponse))
        let apps = ApplicationConnections(controller: proxy, messenger: unavailable)
        let coordinator = ConnectionCoordinator(controller: packet, applications: apps)
        let activity = ConnectionActivityProbe(controller: packet, coordinator: coordinator)
        await #expect(throws: TunnelActivityError.stopFailed) {
            try await activity.stop(chat.id)
        }
        #expect(await proxy.operations.isEmpty)
        #expect(await packet.operations.isEmpty)
    }

    @Test
    func uninstallStopsBothProviders() async {
        await coordinator.deactivate()
        #expect(await packet.operations == [.stop])
        #expect(await proxy.operations == [.stop])
    }

    @Test
    func rejectingAConflictingSelectionDoesNotDisturbExistingMembership() async throws {
        let duplicate = chat.routed(by: browser.routingPolicy)
        await #expect(throws: ConnectionFailure.applicationConflict) {
            try await ActivateTunnelUseCase(coordinator: coordinator).validate(duplicate)
        }
        await #expect(throws: ConnectionFailure.applicationConflict) {
            try await coordinator.activate(duplicate)
        }
        #expect(await messenger.requests.allSatisfy { $0 == .activeProfiles })
        #expect(await proxy.operations.isEmpty)
        #expect(await packet.operations.isEmpty)
    }

    @Test
    func failureToAddDoesNotStopOtherConnections() async {
        await messenger.rejectMutations(.configurationRejected)
        await #expect(throws: ConnectionFailure.engineFailed(.configurationRejected)) {
            try await coordinator.activate(chat)
        }
        #expect(await proxy.operations.isEmpty)
        #expect(await packet.operations.isEmpty)
    }

    @Test
    func liveChangesAddressTheChosenMember() async throws {
        try await coordinator.activate(chat)
        let update = ApplyRoutingPolicyUseCase(messenger: messenger, applications: applications)
        try await update.execute(chat)
        #expect(await messenger.requests.contains(.updateProfile(Self.configuration(chat))))
        await messenger.rejectMutations(.applicationConflict)
        await #expect(throws: RoutingPolicyApplicationError.applicationConflict) {
            try await update.execute(chat)
        }
    }

    @Test
    func statisticsNeverFallThroughToAnotherProfile() async throws {
        let defaultMessenger = RecordingProviderMessenger(outcome: .success(.failure(reason: .tunnelNotRunning)))
        let stats = FetchRuntimeStatisticsUseCase(
            messenger: defaultMessenger, primary: packet, applications: applications)
        let result = try await stats.execute(for: browser.id)
        #expect(result.receivedByteCount == 31)
        #expect(await messenger.requests == [.profileStatistics(browser.id)])
        #expect(await defaultMessenger.requests.isEmpty)
        await #expect(throws: RuntimeStatisticsError.tunnelNotRunning) {
            _ = try await stats.execute(for: primary.id)
        }
        #expect(await defaultMessenger.requests == [.runtimeStatistics])
    }

    private static func application(_ name: String) throws -> Tunnel {
        let app = try ApplicationIdentity(kind: .application, displayName: name, path: "/Applications/\(name).app")
        return try ConnectionTestTunnels.named(name).routed(
            by: RoutingPolicy(mode: .selectedApplications(ApplicationSelection([app]))))
    }

    private static func configuration(_ tunnel: Tunnel) -> TunnelProviderConfiguration {
        TunnelProviderConfiguration(tunnelID: tunnel.id, routingPolicy: tunnel.routingPolicy)
    }
}
