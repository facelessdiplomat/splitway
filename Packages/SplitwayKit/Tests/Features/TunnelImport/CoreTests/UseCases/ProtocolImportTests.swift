#if os(macOS)
    import Foundation
    import Testing
    import TunnelConfigurationTestSupport
    import TunnelImport
    import TunnelLibrary

    @Suite
    struct ProtocolImportTests {
        @Test
        func neverPrintsPastedSecrets() {
            let pasted = ImportPayload.text(ProtocolFixtures.outline)
            #expect(!String(describing: pasted).contains("Y2hhY2hh"))
            #expect(!String(reflecting: pasted).contains("Y2hhY2hh"))
            #expect(Mirror(reflecting: pasted).children.isEmpty)
        }

        @Test
        func waitsForLoginAndNeverImportsAnUnfinishedProfile() async throws {
            let environment = ImportTestEnvironment()
            let text = ProtocolFixtures.openVPN + "\nroute 10.0.0.0 255.0.0.0\nauth-user-pass"
            let preview = try await environment.prepareImport().execute([.text(text)])
            let candidate = try #require(preview.candidates.first)
            #expect(candidate.requiresCredentials)
            #expect(candidate.endpoint?.description == "vpn.example.com:1194")
            #expect(candidate.warnings.map(\.kind) == [.openVPNRoutingOverride])
            #expect(!String(reflecting: candidate).contains("c2VjcmV0"))
            var selection = ImportSelection(preview: preview)
            #expect(!selection.isReady)
            #expect(selection.candidatesToImport.isEmpty)
            selection.setCredentials(username: "user", password: "test", at: 0)
            #expect(selection.isReady)
            let report = try await environment.confirmImport.execute(selection)
            let tunnel = try #require(report.importedTunnels.first)
            #expect(tunnel.profile.text.hasSuffix("<auth-user-pass>\nuser\ntest\n</auth-user-pass>"))
        }

        @Test
        func importsMixedFilesAndPastedTextAndRecognizesDuplicates() async throws {
            let environment = ImportTestEnvironment()
            let payloads: [ImportPayload] = [
                .file(name: "Office.OVPN", contents: Data(ProtocolFixtures.openVPN.utf8)),
                .text(ProtocolFixtures.outline),
                .file(name: "Work.ss", contents: Data("ss://invalid".utf8)),
                .file(name: "Home.conf", contents: Data(WgQuickFixtures.minimal.utf8)),
            ]
            let preview = try await environment.prepareImport().execute(payloads)
            #expect(preview.candidates.map(\.isImportable) == [true, true, false, true])
            #expect(preview.candidates.map(\.proposedName.description) == ["Office", "Lab VPN", "Work", "Home"])

            let report = try await environment.confirmImport.execute(ImportSelection(preview: preview))
            #expect(report.importedTunnels.map(\.profile.fileExtension) == ["ovpn", "ss", "conf"])
            let repeated = try await environment.prepareImport().execute(payloads)
            #expect(!ImportSelection(preview: repeated).hasSelection)
        }
    }
#endif
