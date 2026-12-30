import Testing
import TunnelConfiguration
import TunnelConfigurationTestSupport
import TunnelConnection
import TunnelLibrary

@Suite
struct TunnelSlotDescriptionTests {
    @Test
    func showsTheFirstPeerEndpointAsTheServer() throws {
        let tunnel = try ConnectionTestTunnels.named("Office")

        #expect(TunnelSlotDescription.serverAddress(for: tunnel) == "vpn.example.com:51820")
    }

    #if os(macOS)
        @Test(arguments: [
            (ProtocolFixtures.openVPN, "vpn.example.com:1194"), (ProtocolFixtures.outline, "edge.example:444"),
        ])
        func onlyShowsTheEndpointOfAnImportedProfile(text: String, endpoint: String) throws {
            let profile = try #require(TunnelProfile.parse(text).profile)
            let tunnel = Tunnel(name: try TunnelName("VPN"), profile: profile)

            #expect(TunnelSlotDescription.serverAddress(for: tunnel) == endpoint)
        }
    #endif

    @Test
    func fallsBackToTheTunnelNameWithoutEndpoints() throws {
        let fixture = WgQuickFixtures.minimal.replacingOccurrences(of: "Endpoint = vpn.example.com:51820\n", with: "")
            .replacingOccurrences(of: "Endpoint = vpn.example.com:51820", with: "")
        let configuration = try #require(WgQuickConfigurationParser.parse(fixture).configuration)
        let tunnel = Tunnel(name: try TunnelName("Office"), configuration: configuration)

        #expect(TunnelSlotDescription.serverAddress(for: tunnel) == "Office")
    }
}
