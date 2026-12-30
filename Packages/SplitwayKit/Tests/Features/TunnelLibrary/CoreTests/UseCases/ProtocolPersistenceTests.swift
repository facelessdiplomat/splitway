#if os(macOS)
    import Foundation
    import Testing
    import TunnelConfiguration
    import TunnelConfigurationTestSupport
    import TunnelLibrary

    @Suite
    struct ProtocolPersistenceTests {
        @Test(arguments: [(ProtocolFixtures.outline, "ss"), (ProtocolFixtures.openVPN, "ovpn")])
        func restoresDuplicatesAndExportsProfilesWithoutStoringSecretsInRecords(text: String, suffix: String)
            async throws
        {
            let environment = LibraryTestEnvironment()
            let profile = try #require(TunnelProfile.parse(text).profile)
            let tunnel = try await environment.createTunnel.execute(name: TunnelName("Lab"), profile: profile)
            let copy = try await environment.duplicateTunnel.execute(id: tunnel.id)

            #expect(copy.profile == tunnel.profile)
            #expect(try await environment.loadTunnels.execute().tunnels == [tunnel, copy])
            #expect(await environment.secrets.texts[tunnel.id] == text)

            let records = try JSONEncoder().encode(await environment.records.records)
            let metadata = try #require(String(bytes: records, encoding: .utf8))
            #expect(!metadata.contains("ss://"))
            #expect(!metadata.contains("c2VjcmV0"))

            let file = try await environment.exportTunnels().exportConfiguration(of: tunnel.id)
            #expect(file.fileName == "Lab.\(suffix)")
            #expect(file.contents == text)
            #expect(!String(describing: file).contains("Y2hhY2hh"))
            #expect(!String(reflecting: file).contains("c2VjcmV0"))
            #expect(Mirror(reflecting: file).children.isEmpty)
            let archive = try await environment.exportTunnels().exportAll()
            #expect(String(bytes: archive.contents, encoding: .utf8) == "Lab.\(suffix)\nLab 2.\(suffix)")
        }
    }
#endif
