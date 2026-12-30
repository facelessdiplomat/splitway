#if os(macOS)
    import Testing
    import TunnelConfiguration
    import TunnelConfigurationTestSupport
    import TunnelConnection
    import TunnelEngine
    import TunnelLibrary
    import TunnelLibraryPresentation

    @MainActor
    @Suite
    struct TunnelProfilePresentationTests {
        @Test
        func showsTheProtocolAndTrafficWithoutWireGuardHandshakes() async throws {
            let environment = TunnelListTestEnvironment()
            let profile = try #require(TunnelProfile.parse(ProtocolFixtures.outline).profile)
            let tunnel = try await CreateTunnelUseCase(records: environment.records, secrets: environment.secrets)
                .execute(name: TunnelName("Office"), profile: profile)
            let statistics = RuntimeStatistics(receivedByteCount: 1024, transmittedByteCount: 512)
            let messenger = RecordingStatisticsMessenger(outcome: .success(.runtimeStatistics(statistics: statistics)))
            let model = TunnelDetailModel(
                tunnel: tunnel,
                polling: TunnelStatisticsPolling(fetchStatistics: FetchRuntimeStatisticsUseCase(messenger: messenger))
            )

            await environment.model.load()
            await model.refreshStatistics()

            let row = try #require(environment.model.rows.first)
            #expect(row.protocolName == "Outline")
            #expect(row.serverEndpoint == "edge.example:444")
            #expect(model.peers.isEmpty)
            #expect(model.statisticsProblem == nil)
            #expect(!model.hasUnansweredFirstHandshake)
            #expect(model.tunnelActivity?.receivedByteCount == 1024)
            #expect(model.tunnelActivity?.transmittedByteCount == 512)
            await model.trackStatistics(isTunnelRunning: false)
            #expect(model.tunnelActivity == nil)
        }

        @Test(arguments: [
            (ProtocolFixtures.outline, "Office.ss", ExportedDocumentKind.outline),
            (ProtocolFixtures.openVPN, "Office.ovpn", ExportedDocumentKind.openVPN),
        ])
        func exportsProfilesWithTheirOwnFileTypes(_ text: String, _ filename: String, _ kind: ExportedDocumentKind)
            async throws
        {
            let environment = TunnelExportTestEnvironment()
            let profile = try #require(TunnelProfile.parse(text).profile)
            let tunnel = try await CreateTunnelUseCase(records: environment.records, secrets: environment.secrets)
                .execute(name: TunnelName("Office"), profile: profile)
            environment.model.requestExport(of: tunnel.id, named: "Office")

            await environment.model.confirmExport()

            let document = try #require(environment.model.document)
            #expect(document.fileName == filename)
            #expect(document.kind == kind)
            #expect(String(bytes: document.contents, encoding: .utf8) == profile.text)
        }
    }
#endif
