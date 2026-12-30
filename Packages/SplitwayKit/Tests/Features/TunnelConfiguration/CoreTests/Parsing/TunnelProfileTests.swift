import Foundation
import Testing
import TunnelConfiguration
import TunnelConfigurationTestSupport

@Suite
struct TunnelProfileTests {
    @Test
    func delegatesWireGuardProfilesToTheExistingParser() throws {
        let wireGuard = WgQuickConfigurationParser.parse(WgQuickFixtures.wgQuickHooks)
        let result = TunnelProfile.parse(WgQuickFixtures.wgQuickHooks)
        let configuration = try #require(wireGuard.configuration)

        #expect(result.profile == .wireGuard(configuration))
        #expect(result.issues == wireGuard.issues)
        #expect(result.profile?.text == WgQuickConfigurationSerializer.serialize(configuration))
    }

    #if os(macOS)
        @Test
        func readsAStaticOutlineAccessKey() throws {
            let result = TunnelProfile.parse(" \n" + ProtocolFixtures.outline + "\n")
            guard case .outline(let accessKey) = try #require(result.profile) else {
                Issue.record("Expected Outline")
                return
            }

            #expect(result.issues.isEmpty)
            #expect(accessKey.text == ProtocolFixtures.outline)
            #expect(accessKey.endpoint.description == "edge.example:444")
            #expect(accessKey.cipher == "chacha20-ietf-poly1305")
            #expect(accessKey.password == "secret")
            #expect(!String(reflecting: accessKey).contains("secret"))
            #expect(!String(describing: accessKey).contains("Y2hhY2hh"))
            #expect(Mirror(reflecting: accessKey).children.isEmpty)
        }

        @Test(arguments: [
            ("ss://YWVzLTI1Ni1nY206c2VjcmV0@[2001:db8::4]:443/", "[2001:db8::4]:443", "secret"),
            ("ss://aes-256-gcm:a%3Ab%40@host.example:1", "host.example:1", "a:b@"),
            ("ss://YWVzLTEyOC1nY206czpjcmV0QDE5OC41MS4xMDAuOTo0NDQ=#Lab", "198.51.100.9:444", "s:cret"),
        ])
        func acceptsEncodedAndLegacyAccessKeys(key: String, endpoint: String, password: String) throws {
            guard case .outline(let profile) = try #require(TunnelProfile.parse(key).profile) else {
                Issue.record("Expected Outline")
                return
            }

            #expect(profile.endpoint.description == endpoint)
            #expect(profile.password == password)
        }

        @Test(arguments: [
            "ss://bad@example.com:1", "ss://aes-256-cfb:secret@example.com:1",
            "ss://aes-256-gcm:secret@example.com:0", "ss://aes-256-gcm:secret@192.0.2.1",
            "ss://aes-256-gcm:secret@example.com:1/?plugin=unsupported", "ss://aes-256-gcm:@example.com:1",
            "ss://aes-256-gcm:sec%00ret@example.com:1", "ss://aes-256-gcm:secret@example.com:1/path",
            "ss://aes-256-gcm:my secret@example.com:1", "ss://aes-256-gcm:secret@example.com:1/?prefix=foo",
            "ssconf://example.com/secret", "ss://aes-256-gcm:secret@example.com:1\nignored",
        ])
        func rejectsUnsupportedOutlineKeysWithoutEchoingSecrets(_ key: String) {
            let result = TunnelProfile.parse(key)
            #expect(result.profile == nil)
            #expect(result.issues.map(\.kind) == [.invalidOutlineKey])
            #expect(!String(reflecting: result).contains("secret"))
        }

        @Test
        func preservesInlineOpenVPNMaterialOnlyInExplicitSerialization() throws {
            let result = TunnelProfile.parse(ProtocolFixtures.openVPN)
            guard case .openVPN(let profile) = try #require(result.profile) else {
                Issue.record("Expected OpenVPN")
                return
            }

            #expect(profile.endpoint.description == "vpn.example.com:1194")
            #expect(profile.text == ProtocolFixtures.openVPN)
            #expect(!String(describing: result).contains("c2VjcmV0"))
            #expect(!String(reflecting: profile).contains("PRIVATE KEY"))
            #expect(Mirror(reflecting: profile).children.isEmpty)
        }

        @Test(arguments: [
            "dev tap", "up /bin/true", "script-security 2", "config another.ovpn", "auth-user-pass login.txt",
            "ca /path/to/ca", "plugin plugin.so", "management localhost 5555", "remote broken.example 65536",
            "<auth-user-pass> # note\nuser\nsecret\n</auth-user-pass>",
            "<key>\nsecret", "--down script", "auth-user-pass", "key local.key", "log profile.txt",
        ])
        func refusesUnsafeOrIncompleteOpenVPNProfiles(_ directive: String) {
            let result = TunnelProfile.parse(ProtocolFixtures.openVPN + "\n" + directive)
            #expect(result.profile == nil)
            #expect(result.issues.first?.severity == .error)
            #expect(!String(reflecting: result).contains("secret"))
        }

        @Test
        func rejectsEncryptedPrivateKeysAndMultipleControlKeys() {
            let encrypted = ProtocolFixtures.openVPN.replacingOccurrences(
                of: "PRIVATE KEY", with: "ENCRYPTED PRIVATE KEY")
            #expect(TunnelProfile.parse(encrypted).profile == nil)
            #expect(TunnelProfile.parse(ProtocolFixtures.openVPN + "\n<tls-auth>\nkey\n</tls-auth>").profile == nil)
        }

        @Test
        func promptsForMissingInlineLoginAndPreservesTheRestOfTheProfile() throws {
            let bare = ProtocolFixtures.openVPN + "\nauth-user-pass # prompt\nverb 3\n"
            #expect(OpenVPNProfile.requiresCredentials(in: bare))
            #expect(TunnelProfile.parse(bare).profile == nil)
            let filled = try #require(
                OpenVPNProfile.replacingCredentials(in: bare, username: "Alice", password: "p#a;ss")
            )
            #expect(filled.hasSuffix("\n<auth-user-pass>\nAlice\np#a;ss\n</auth-user-pass>\nverb 3\n"))
            #expect(!OpenVPNProfile.requiresCredentials(in: filled))
            guard case .openVPN(let profile) = try #require(TunnelProfile.parse(filled).profile) else {
                Issue.record("Expected OpenVPN")
                return
            }
            #expect(profile.hasCredentials)
            let changed = try #require(
                OpenVPNProfile.replacingCredentials(in: filled, username: "Bob", password: "new")
            )
            #expect(!changed.contains("Alice"))
            #expect(!changed.contains("p#a;ss"))
        }

        @Test(arguments: ["", "\n", "pw\nremote another.example", "pw</auth-user-pass>", "pw\0"])
        func refusesCredentialInjection(_ password: String) {
            let bare = ProtocolFixtures.openVPN + "\nauth-user-pass"
            #expect(OpenVPNProfile.replacingCredentials(in: bare, username: "user", password: password) == nil)
        }

        @Test(arguments: ["cipher none", "cipher AES-128-CBC", "compress lzo", "tls-cipher unsupported", "port 1194"])
        func rejectsUnsupportedSecurityAndTransportOptions(_ directive: String) {
            #expect(TunnelProfile.parse(ProtocolFixtures.openVPN + "\n" + directive).profile == nil)
        }

        @Test
        func recognizesProviderOptionsAndWarnsWhenRoutingOrRemotesAreOverridden() throws {
            let text =
                ProtocolFixtures.openVPN + "\n" + """
                    redirect-gateway def1
                    remote second.example 443 tcp
                    data-ciphers AES-256-GCM:AES-128-GCM:CHACHA20-POLY1305
                    setenv opt block-outside-dns
                    verify-x509-name "vpn.example.com" name
                    """
            let result = TunnelProfile.parse(text.replacingOccurrences(of: "\n", with: "\r\n"))
            let profile = try #require(result.profile)

            #expect(profile.endpoint?.description == "vpn.example.com:1194")
            #expect(result.issues.map(\.kind) == [.openVPNRoutingOverride, .additionalOpenVPNRemotes])
        }

        @Test(arguments: ["ca", "tls-crypt", "cert", "key"])
        func refusesIncompleteKeyMaterial(_ block: String) throws {
            let text = ProtocolFixtures.openVPN
            let opening = try #require(text.range(of: "<\(block)>"))
            let closing = try #require(text.range(of: "</\(block)>"))
            let incomplete = text.replacingCharacters(in: opening.lowerBound..<closing.upperBound, with: "")
            #expect(TunnelProfile.parse(incomplete).profile == nil)
        }

        @Test
        func enforcesTheInputLimitBeforeDecodingAnyCredentials() {
            let input = "ss://" + String(repeating: "s", count: WgQuickConfigurationParser.maximumConfigurationSize)
            let result = TunnelProfile.parse(input)
            #expect(result.issues.map(\.kind) == [.configurationTooLarge])
            #expect(result.profile == nil)
        }
    #else
        @Test(arguments: [ProtocolFixtures.outline, ProtocolFixtures.openVPN])
        func onlyOffersWireGuardOnMobile(_ text: String) {
            #expect(TunnelProfile.parse(text).profile == nil)
        }
    #endif
}
