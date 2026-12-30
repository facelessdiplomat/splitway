import AppRouting
import Foundation
import ProviderMessaging
import Testing
import TunnelLibrary

@Suite
struct TunnelProviderConfigurationCodecTests {
    @Test
    func keepsTheTunnelAndItsPolicyInTheProviderConfiguration() throws {
        let configuration = TunnelProviderConfiguration(
            tunnelID: TunnelIdentifier(),
            routingPolicy: RoutingPolicy(
                mode: .selectedApplications(
                    ApplicationSelection([
                        try ApplicationIdentity(kind: .commandLineTool, displayName: "curl", path: "/usr/bin/curl")
                    ])
                ),
                whenTunnelUnavailable: .bypass
            )
        )

        let dictionary = try TunnelProviderConfigurationCodec.dictionary(for: configuration)

        #expect(try TunnelProviderConfigurationCodec.configuration(from: dictionary) == configuration)
    }

    @Test
    func distinguishesFreshActivationsFromUnversionedSlots() throws {
        let original = TunnelProviderConfiguration(tunnelID: TunnelIdentifier(), routingPolicy: .default)
        let slot = try TunnelProviderConfigurationCodec.dictionary(for: original)
        #expect(try TunnelProviderConfigurationCodec.configuration(from: slot).activationID == nil)
        let activated = TunnelProviderConfiguration(
            tunnelID: original.tunnelID, routingPolicy: .default, activationID: UUID())
        let updated = try TunnelProviderConfigurationCodec.dictionary(for: activated)

        #expect(try TunnelProviderConfigurationCodec.configuration(from: updated) == activated)
    }

    @Test
    func reportsASlotWithoutConfiguration() {
        #expect(throws: TunnelProviderConfigurationError.missing) {
            try TunnelProviderConfigurationCodec.configuration(from: nil)
        }
        #expect(throws: TunnelProviderConfigurationError.missing) {
            try TunnelProviderConfigurationCodec.configuration(from: ["unrelated": 1])
        }
    }

    @Test
    func reportsAConfigurationFromAnotherVersion() {
        let dictionary: [String: Any] = [
            TunnelProviderConfigurationCodec.payloadKey: Data(#"{"protocolVersion":7,"payload":{}}"#.utf8)
        ]

        #expect(throws: TunnelProviderConfigurationError.unsupportedVersion(7)) {
            try TunnelProviderConfigurationCodec.configuration(from: dictionary)
        }
    }

    @Test
    func reportsACorruptedConfiguration() {
        let dictionary: [String: Any] = [TunnelProviderConfigurationCodec.payloadKey: Data("garbage".utf8)]

        #expect(throws: TunnelProviderConfigurationError.malformed) {
            try TunnelProviderConfigurationCodec.configuration(from: dictionary)
        }
    }
}
