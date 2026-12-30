import AppRouting
import Foundation
import PacketTunnel
import ProviderMessaging
import Testing
import TransparentProxy
import TunnelConfiguration
import TunnelConfigurationTestSupport
import TunnelEngine
import TunnelLibrary
import TunnelLibraryTestSupport

@Suite
struct TransparentProxyMessageHandlerTests {
    private let browser = TunnelIdentifier()
    private let mail = TunnelIdentifier()
    private let activationID = UUID()
    private let store = MemoryProxyProfileStore()

    @Test
    func appliesARoutingPolicyOfSelectedApplications() async throws {
        let handler = makeHandler()
        try await handler.start(configuration: initialSlot())
        let policy = RoutingPolicy(mode: try TransparentProxyTestEnvironment.selectedMail())

        #expect(await handler.handle(.applyRoutingPolicy(policy: policy)) == .routingPolicyApplied)
        #expect(await handler.handle(.activeProfiles) == .profiles([configuration(browser, policy.mode)]))
        await handler.stop()
    }

    @Test
    func rejectsARoutingPolicyOfAnotherMode() async throws {
        let handler = makeHandler()
        try await handler.start(configuration: initialSlot())

        let response = await handler.handle(.applyRoutingPolicy(policy: .default))

        #expect(response == .failure(reason: .routingPolicyRejected))
        #expect(
            await handler.handle(.addProfile(configuration(mail, .allTraffic)))
                == .failure(reason: .routingPolicyRejected))
        await handler.stop()
    }

    @Test
    func reportsTheStatisticsAndHealthOfTheRunningTunnel() async throws {
        let environment = TransparentProxyTestEnvironment()
        let handler = makeHandler(session: environment.session)
        try await handler.start(configuration: initialSlot())
        let statistics = RuntimeStatistics(peers: [
            PeerRuntimeStatistics(
                publicKey: try PublicKey(base64Encoded: SampleKeys.firstPeerPublicKeyText),
                receivedByteCount: 10,
                transmittedByteCount: 20,
                latestHandshake: Date(timeIntervalSince1970: 1_793_268_000)
            )
        ])
        environment.engine.network.state.update { snapshot in snapshot.statistics = statistics }

        #expect(await handler.handle(.runtimeStatistics) == .runtimeStatistics(statistics: statistics))
        #expect(await handler.handle(.profileStatistics(browser)) == .runtimeStatistics(statistics: statistics))
        #expect(await handler.handle(.profileStatistics(mail)) == .failure(reason: .tunnelNotRunning))
        #expect(await handler.handle(.healthCheck) == .health(isTunnelRunning: true))
        await handler.stop()
    }

    @Test
    func reportsThatTheTunnelIsNotRunningBeforeTheStart() async throws {
        let handler = makeHandler()
        let policy = RoutingPolicy(mode: try TransparentProxyTestEnvironment.selectedBrowser())

        #expect(await handler.handle(.applyRoutingPolicy(policy: policy)) == .failure(reason: .tunnelNotRunning))
        #expect(await handler.handle(.runtimeStatistics) == .failure(reason: .tunnelNotRunning))
        #expect(await handler.handle(.healthCheck) == .health(isTunnelRunning: false))
    }

    @Test
    func restoresOnlyTheSurvivingProfilesAndPoliciesForTheCurrentActivation() async throws {
        let first = makeHandler()
        let initial = try initialSlot()
        let second = try mailConfiguration()
        try await first.start(configuration: initial)
        let original = configuration(browser, initial.routingPolicy.mode)
        #expect(await first.handle(.addProfile(second)) == .profiles([original, second]))
        #expect(await first.handle(.removeProfile(browser)) == .profiles([second]))
        let changed = configuration(mail, initial.routingPolicy.mode)
        #expect(await first.handle(.updateProfile(changed)) == .profiles([changed]))
        await first.stop()

        let restarted = makeHandler()
        try await restarted.start(configuration: initial)
        #expect(await restarted.handle(.activeProfiles) == .profiles([changed]))
        #expect(await restarted.handle(.removeProfile(mail)) == .profiles([]))
        await restarted.stop()

        let afterRemoval = makeHandler()
        await #expect(throws: TransparentProxyError.notRunning) {
            try await afterRemoval.start(configuration: initial)
        }
        try await afterRemoval.start(configuration: initialSlot(token: UUID()))
        #expect(await afterRemoval.handle(.activeProfiles) == .profiles([original]))
        await afterRemoval.stop()
    }

    @Test
    func refusesConflictsAndMissingSecretsWithoutMutatingTheGroup() async throws {
        let handler = makeHandler()
        let initial = try initialSlot()
        try await handler.start(configuration: initial)
        let duplicateApplication = configuration(mail, initial.routingPolicy.mode)
        let unavailable = try configuration(TunnelIdentifier(), TransparentProxyTestEnvironment.selectedMail())
        #expect(await handler.handle(.addProfile(duplicateApplication)) == .failure(reason: .applicationConflict))
        #expect(await handler.handle(.addProfile(unavailable)) == .failure(reason: .configurationRejected))
        let expected = [configuration(browser, initial.routingPolicy.mode)]
        #expect(await handler.handle(.activeProfiles) == .profiles(expected))
        #expect(try await store.load(for: activationID) == expected)
        await handler.stop()
    }

    @Test
    func preservesThePreviousMembershipWhenDurableStorageFails() async throws {
        let handler = makeHandler()
        let initial = try initialSlot()
        try await handler.start(configuration: initial)
        await store.failSaves()
        let second = try mailConfiguration()
        #expect(await handler.handle(.addProfile(second)) == .failure(reason: .internalFailure))
        #expect(await handler.handle(.removeProfile(browser)) == .failure(reason: .internalFailure))
        let update = configuration(browser, second.routingPolicy.mode)
        #expect(await handler.handle(.updateProfile(update)) == .failure(reason: .internalFailure))
        #expect(
            await handler.handle(.activeProfiles) == .profiles([configuration(browser, initial.routingPolicy.mode)]))
        await handler.stop()
    }

    @Test
    func stopsPartialRestorationWhenAMemberIsUnavailable() async throws {
        let initial = try initialSlot()
        let available = configuration(browser, initial.routingPolicy.mode)
        let unavailable = try configuration(TunnelIdentifier(), TransparentProxyTestEnvironment.selectedMail())
        try await store.save([available, unavailable], for: activationID)
        let handler = makeHandler()

        await #expect(throws: TransparentProxyError.engineFailed(.configurationRejected)) {
            try await handler.start(configuration: initial)
        }
        #expect(await handler.handle(.healthCheck) == .health(isTunnelRunning: false))
        #expect(await handler.handle(.activeProfiles) == .profiles([]))
        #expect(try await store.load(for: activationID) == [available, unavailable])
    }

    @Test
    func reportsOnlyCommittedMembersWhileAnotherProfileIsStarting() async throws {
        let initial = try initialSlot()
        let original = configuration(browser, initial.routingPolicy.mode)
        let second = try mailConfiguration()
        let handler = makeHandler()
        try await handler.start(configuration: initial)
        let (started, signal) = AsyncStream<Void>.makeStream()
        let (resume, release) = AsyncStream<Void>.makeStream()
        await store.delayNextSave {
            signal.finish()
            for await _ in resume {}
        }
        let addition = Task { await handler.handle(.addProfile(second)) }
        for await _ in started {}

        #expect(await handler.handle(.activeProfiles) == .profiles([original]))
        #expect(await handler.handle(.removeProfile(browser)) == .failure(reason: .routingPolicyRejected))
        release.finish()
        #expect(await addition.value == .profiles([original, second]))
        await handler.stop()
    }

    @Test
    func allowsRemovingALegacyProfileButRequiresANewActivationToAddAnother() async throws {
        let handler = makeHandler()
        let initial = try configuration(browser, TransparentProxyTestEnvironment.selectedBrowser())
        try await handler.start(configuration: initial)
        let second = try mailConfiguration()
        #expect(await handler.handle(.addProfile(second)) == .failure(reason: .routingPolicyRejected))
        #expect(await handler.handle(.removeProfile(browser)) == .profiles([]))
        await handler.stop()
    }

    private func makeHandler(session: TransparentProxySession? = nil) -> TransparentProxyMessageHandler {
        let secrets = InMemoryTunnelSecretStore(texts: [
            browser: WgQuickFixtures.minimal, mail: WgQuickFixtures.minimal,
        ])
        return TransparentProxyMessageHandler(
            group: TransparentProxyGroup { session ?? TransparentProxyTestEnvironment().session },
            loadActiveTunnel: LoadActiveTunnelUseCase(secrets: secrets),
            store: store
        )
    }

    private func initialSlot(token: UUID? = nil) throws -> TunnelProviderConfiguration {
        TunnelProviderConfiguration(
            tunnelID: browser,
            routingPolicy: RoutingPolicy(mode: try TransparentProxyTestEnvironment.selectedBrowser()),
            activationID: token ?? activationID
        )
    }

    private func mailConfiguration() throws -> TunnelProviderConfiguration {
        try configuration(mail, TransparentProxyTestEnvironment.selectedMail())
    }

    private func configuration(_ id: TunnelIdentifier, _ mode: RoutingMode) -> TunnelProviderConfiguration {
        TunnelProviderConfiguration(tunnelID: id, routingPolicy: RoutingPolicy(mode: mode))
    }
}
