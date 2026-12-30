import ProviderMessaging
import Testing
import TunnelLibrary

@testable import ProviderMessagingInfrastructure

@Suite
struct ProviderReplyTimeoutTests {
    @Test
    func allowsAHandshakeOnlyForAnAdditionalProfile() {
        let configuration = TunnelProviderConfiguration(tunnelID: TunnelIdentifier(), routingPolicy: .default)
        let regular: [ProviderRequest] = [
            .activeProfiles, .profileStatistics(configuration.tunnelID), .removeProfile(configuration.tunnelID),
            .updateProfile(configuration), .runtimeStatistics, .applyRoutingPolicy(policy: .default), .healthCheck,
        ]
        for request in regular {
            #expect(TunnelProviderSessionMessenger.replyTimeout(for: request) == .seconds(3))
        }
        #expect(TunnelProviderSessionMessenger.replyTimeout(for: .addProfile(configuration)) > .seconds(20))
    }
}
