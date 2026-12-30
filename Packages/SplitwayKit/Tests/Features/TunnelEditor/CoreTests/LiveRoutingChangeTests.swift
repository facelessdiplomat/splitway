import AppRouting
import Testing
import TunnelConfiguration
import TunnelConfigurationTestSupport
import TunnelEditor
import TunnelLibrary

@Suite
struct LiveRoutingChangeTests {
    private static let applications = RoutingPolicy(mode: .selectedApplications(ApplicationSelection([])))

    @Test
    func appliesANewSelectionOfAnUnchangedTunnelLive() throws {
        let tunnel = try Self.tunnel(routedBy: Self.applications)
        let selection = RoutingPolicy(mode: .selectedApplications(ApplicationSelection([try Self.browser()])))

        #expect(LiveRoutingChange.isPossible(from: tunnel, to: tunnel.profile, routedBy: selection))
    }

    @Test
    func appliesANewServiceSelectionOfAnUnchangedTunnelLive() throws {
        let tunnel = try Self.tunnel(routedBy: RoutingPolicy(mode: .selectedServices(ServiceSelection([]))))
        let selection = RoutingPolicy(mode: .selectedServices(ServiceSelection([try ServiceIdentifier("telegram")])))

        #expect(LiveRoutingChange.isPossible(from: tunnel, to: tunnel.profile, routedBy: selection))
    }

    @Test
    func needsARestartToStartRoutingServices() throws {
        let allTraffic = try Self.tunnel(routedBy: .default)
        let services = RoutingPolicy(mode: .selectedServices(ServiceSelection([try ServiceIdentifier("telegram")])))

        #expect(!LiveRoutingChange.isPossible(from: allTraffic, to: allTraffic.profile, routedBy: services))
    }

    @Test
    func needsARestartWhenTheConfigurationChanges() throws {
        let tunnel = try Self.tunnel(routedBy: Self.applications)
        let changed = try #require(WgQuickConfigurationParser.parse(WgQuickFixtures.multiplePeers).configuration)

        #expect(!LiveRoutingChange.isPossible(from: tunnel, to: .wireGuard(changed), routedBy: Self.applications))
        #expect(!LiveRoutingChange.isPossible(from: tunnel, to: nil, routedBy: Self.applications))
    }

    #if os(macOS)
        @Test(arguments: [ProtocolFixtures.outline, ProtocolFixtures.openVPN])
        func appliesASelectionOnlyToAnUnchangedProfile(_ text: String) throws {
            let profile = try #require(TunnelProfile.parse(text).profile)
            let tunnel = Tunnel(name: try TunnelName("Work"), profile: profile, routingPolicy: Self.applications)
            let wireGuard = try Self.tunnel(routedBy: Self.applications)

            #expect(LiveRoutingChange.isPossible(from: tunnel, to: profile, routedBy: Self.applications))
            #expect(!LiveRoutingChange.isPossible(from: tunnel, to: wireGuard.profile, routedBy: Self.applications))
            #expect(!LiveRoutingChange.isPossible(from: tunnel, to: profile, routedBy: .default))
        }
    #endif

    @Test
    func needsARestartWhenTheModeChanges() throws {
        let allTraffic = try Self.tunnel(routedBy: .default)
        let applications = try Self.tunnel(routedBy: Self.applications)

        #expect(
            !LiveRoutingChange.isPossible(from: allTraffic, to: allTraffic.profile, routedBy: Self.applications))
        #expect(!LiveRoutingChange.isPossible(from: applications, to: applications.profile, routedBy: .default))
    }

    private static func tunnel(routedBy policy: RoutingPolicy) throws -> Tunnel {
        let configuration = try #require(WgQuickConfigurationParser.parse(WgQuickFixtures.minimal).configuration)
        return Tunnel(name: try TunnelName("Browsing"), configuration: configuration, routingPolicy: policy)
    }

    private static func browser() throws -> ApplicationIdentity {
        try ApplicationIdentity(kind: .application, displayName: "Browser", path: "/Applications/Browser.app")
    }
}
