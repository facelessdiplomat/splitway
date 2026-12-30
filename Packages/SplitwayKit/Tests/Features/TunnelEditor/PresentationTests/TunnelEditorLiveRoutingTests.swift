import AppRouting
import Foundation
import ProviderMessaging
import Testing
import TunnelConfiguration
import TunnelConfigurationTestSupport
import TunnelConnection
import TunnelConnectionTestSupport
import TunnelEditorPresentation
import TunnelLibrary

@MainActor
@Suite
struct TunnelEditorLiveRoutingTests {
    private static let connectedMoment = Date(timeIntervalSince1970: 1_793_268_000)
    private static let applications = RoutingPolicy(mode: .selectedApplications(ApplicationSelection([])))

    @Test
    func appliesANewSelectionOfTheActiveTunnelWithoutRestarting() async throws {
        let environment = TunnelEditorTestEnvironment(
            controller: FakeSystemTunnelController(status: .connected(since: Self.connectedMoment))
        )
        let browsing = try await environment.storeTunnel(named: "Browsing", routedBy: Self.applications)
        try await environment.controller.install(browsing)
        let editor = environment.editor(for: browsing)
        let selection = ApplicationSelection([try Self.browser()])
        editor.routing.setApplications(selection)

        await editor.save()

        #expect(!editor.isConfirmingRestart)
        #expect(environment.savedTunnels.map(\.routingPolicy.mode) == [.selectedApplications(selection)])
        #expect(
            await environment.messenger.requests
                == environment.savedTunnels.map { tunnel in .applyRoutingPolicy(policy: tunnel.routingPolicy) })
        #expect(await environment.controller.operations == [.install(browsing.id)])
    }

    #if os(macOS)
        @Test
        func checksForConflictsBeforeMovingThePrimaryVPNToSelectedApps() async throws {
            let environment = TunnelEditorTestEnvironment(
                controller: FakeSystemTunnelController(status: .connected(since: Self.connectedMoment)))
            let primary = try await environment.storeTunnel(named: "Primary")
            try await environment.controller.install(primary)
            let selection = ApplicationSelection([try Self.browser()])
            let appPolicy = RoutingPolicy(mode: .selectedApplications(selection))
            let browsing = try await environment.storeTunnel(named: "Browsing", routedBy: appPolicy)
            let proxy = FakeSystemTunnelController(
                installed: browsing.id, status: .connected(since: Self.connectedMoment))
            let active = TunnelProviderConfiguration(tunnelID: browsing.id, routingPolicy: appPolicy)
            let messenger = RecordingProviderMessenger(outcome: .success(.profiles([active])))
            environment.applications = ApplicationConnections(controller: proxy, messenger: messenger)
            let editor = environment.editor(for: primary)
            editor.routing.selectMode(.selectedApplications)
            editor.routing.setApplications(selection)

            await editor.save()
            try #require(editor.isConfirmingRestart)
            await editor.confirmRestart()

            #expect(editor.failure == .applicationConflict)
            #expect(environment.savedTunnels.isEmpty)
            #expect(await environment.records.records.first?.routingPolicy == primary.routingPolicy)
            #expect(await environment.controller.operations == [.install(primary.id)])
            #expect(await proxy.operations.isEmpty)
            #expect(await messenger.requests == [.activeProfiles])
        }

        @Test(arguments: [ProtocolFixtures.openVPN, ProtocolFixtures.outline])
        func appliesANewSelectionWithoutRestartingAnImportedTunnel(_ text: String) async throws {
            let environment = TunnelEditorTestEnvironment(
                controller: FakeSystemTunnelController(status: .connected(since: Self.connectedMoment)))
            let profile = try #require(TunnelProfile.parse(text).profile)
            let tunnel = try await CreateTunnelUseCase(records: environment.records, secrets: environment.secrets)
                .execute(name: TunnelName("Browsing"), profile: profile, routingPolicy: Self.applications)
            try await environment.controller.install(tunnel)
            let editor = environment.editor(for: tunnel)
            let selection = ApplicationSelection([try Self.browser()])
            editor.routing.setApplications(selection)

            await editor.save()

            let saved = try #require(environment.savedTunnels.first)
            #expect(saved.profile == profile)
            #expect(saved.routingPolicy.mode == .selectedApplications(selection))
            #expect(await environment.messenger.requests == [.applyRoutingPolicy(policy: saved.routingPolicy)])
            #expect(await environment.controller.operations == [.install(tunnel.id)])
        }
    #endif

    @Test
    func rejectsAConflictWithoutSavingOrStoppingEitherTunnel() async throws {
        let environment = TunnelEditorTestEnvironment(
            controller: FakeSystemTunnelController(status: .connected(since: Self.connectedMoment)),
            providerOutcome: .success(.failure(reason: .applicationConflict)))
        let browsing = try await environment.storeTunnel(named: "Browsing", routedBy: Self.applications)
        try await environment.controller.install(browsing)
        let editor = environment.editor(for: browsing)
        editor.setText("Renamed", for: .name)
        editor.routing.setApplications(ApplicationSelection([try Self.browser()]))

        await editor.save()

        #expect(!editor.isConfirmingRestart)
        #expect(editor.failure == .applicationConflict)
        #expect(environment.savedTunnels.isEmpty)
        #expect(try await environment.storedNames() == ["Browsing"])
        #expect(await environment.records.records.first?.routingPolicy == Self.applications)
        #expect(await environment.controller.operations == [.install(browsing.id)])
    }

    @Test
    func savesAUniqueNameAndLiveSelectionTogether() async throws {
        let environment = TunnelEditorTestEnvironment(
            controller: FakeSystemTunnelController(status: .connected(since: Self.connectedMoment)))
        let browsing = try await environment.storeTunnel(named: "Browsing", routedBy: Self.applications)
        _ = try await environment.storeTunnel(named: "Office")
        try await environment.controller.install(browsing)
        let editor = environment.editor(for: browsing)
        editor.setText("Office", for: .name)
        editor.routing.setApplications(ApplicationSelection([try Self.browser()]))
        await environment.records.failSaves(afterSuccessfulSaves: 1)

        await editor.save()

        #expect(editor.failure == nil)
        #expect(try await environment.storedNames() == ["Office 2", "Office"])
        #expect(await environment.records.records.first?.routingPolicy == editor.routing.policy)
        #expect(await environment.messenger.requests == [.applyRoutingPolicy(policy: editor.routing.policy)])
        #expect(environment.savedTunnels.first?.name.description == "Office 2")
    }

    @Test
    func reinstatesThePreviousLivePolicyIfStorageFails() async throws {
        let environment = TunnelEditorTestEnvironment(
            controller: FakeSystemTunnelController(status: .connected(since: Self.connectedMoment)))
        let browsing = try await environment.storeTunnel(named: "Browsing", routedBy: Self.applications)
        try await environment.controller.install(browsing)
        let editor = environment.editor(for: browsing)
        editor.routing.setApplications(ApplicationSelection([try Self.browser()]))
        await environment.records.failSaves(afterSuccessfulSaves: 0)

        await editor.save()

        #expect(editor.failure == .saving(.storage(.unavailable)))
        #expect(
            await environment.messenger.requests == [
                .applyRoutingPolicy(policy: editor.routing.policy),
                .applyRoutingPolicy(policy: Self.applications),
            ])
        #expect(environment.savedTunnels.isEmpty)
    }

    @Test
    func asksToRestartWhenTheProviderCannotApplyTheSelection() async throws {
        let environment = TunnelEditorTestEnvironment(
            controller: FakeSystemTunnelController(status: .connected(since: Self.connectedMoment)),
            providerOutcome: .failure(.extensionUnavailable)
        )
        let browsing = try await environment.storeTunnel(named: "Browsing", routedBy: Self.applications)
        try await environment.controller.install(browsing)
        let editor = environment.editor(for: browsing)
        editor.routing.setApplications(ApplicationSelection([try Self.browser()]))

        await editor.save()

        #expect(editor.isConfirmingRestart)
        #expect(environment.savedTunnels.isEmpty)
    }

    private static func browser() throws -> ApplicationIdentity {
        try ApplicationIdentity(kind: .application, displayName: "Browser", path: "/Applications/Browser.app")
    }
}
