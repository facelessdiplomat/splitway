#if os(macOS)
    import SharedKernel
    import Testing
    import TunnelConfiguration
    import TunnelCoreAdapter
    import TunnelEngine

    @Suite
    struct TunnelCoreProfileEngineTests {
        @Test
        func parallelProfilesHaveIndependentHandlesEvenWithTheSameInterfaceAddresses() async throws {
            let first = try #require(TunnelProfile.parse("ss://YWVzLTI1Ni1nY206dGVzdA@192.0.2.10:443").profile)
            let second = try #require(TunnelProfile.parse("ss://YWVzLTI1Ni1nY206bWFpbA@192.0.2.20:443").profile)
            let engine = TunnelCoreProfileEngine()
            async let browser = engine.prepare(first)
            async let mail = engine.prepare(second)
            let (browserConnection, mailConnection) = try await (browser, mail)
            #expect(browserConnection.server != mailConnection.server)
            #expect(browserConnection.interface.addresses == mailConnection.interface.addresses)
            let browserNetwork = try browserConnection.startNetwork()
            defer { browserNetwork.stop() }
            let mailNetwork = try mailConnection.startNetwork()
            defer { mailNetwork.stop() }
            browserNetwork.stop()
            #expect(throws: TunnelEngineError.deviceNotRunning) { try browserNetwork.runtimeStatistics() }
            #expect(try mailNetwork.runtimeStatistics().receivedByteCount == 0)
        }

        @Test
        func preparesOutlineWithoutSendingTrafficAndAttachesOnlyOnce() async throws {
            let input = "ss://YWVzLTI1Ni1nY206dGVzdA@192.0.2.10:443/?outline=1"
            let profile = try #require(TunnelProfile.parse(input).profile)
            let connection = try await TunnelCoreProfileEngine().prepare(profile)
            #expect(connection.server == (try IPAddress("192.0.2.10")))
            #expect(connection.interface.dnsServers == [try IPAddress("1.1.1.1")])
            let network = try connection.startNetwork()
            defer { network.stop() }
            #expect(try network.runtimeStatistics() == RuntimeStatistics(receivedByteCount: 0, transmittedByteCount: 0))
            #expect(throws: TunnelEngineError.deviceNotRunning) { try connection.startNetwork() }
        }

        @Test
        func rejectsMalformedCertificateBeforeDialing() async throws {
            let text = """
                client
                dev tun
                remote 192.0.2.15 443 tcp
                <ca>
                invalid
                </ca>
                <tls-crypt>
                invalid
                </tls-crypt>
                """
            let profile = try #require(TunnelProfile.parse(text).profile)
            await #expect(throws: TunnelEngineError.configurationRejected) {
                try await TunnelCoreProfileEngine().prepare(profile)
            }
        }
    }
#endif
