#if os(macOS)
    import AppRouting
    import Testing
    import TunnelConfiguration
    import TunnelConfigurationTestSupport
    import TunnelEditorPresentation
    import TunnelLibrary

    @MainActor
    @Suite
    struct TunnelProfileEditorTests {
        @Test
        func editsRoutingWithoutShowingTheAccessKey() async throws {
            let environment = TunnelEditorTestEnvironment()
            let profile = try #require(TunnelProfile.parse(ProtocolFixtures.outline).profile)
            let tunnel = try await CreateTunnelUseCase(records: environment.records, secrets: environment.secrets)
                .execute(name: TunnelName("Office"), profile: profile)
            let editor = environment.editor(for: tunnel)
            #expect(editor.mode == .form)
            #expect(editor.rawText.isEmpty)
            #expect(editor.protocolName == "Outline")
            #expect(editor.serverEndpoint == "edge.example:444")
            #expect(!editor.usesWireGuardForm)
            #expect(editor.canSave)
            editor.setText("Travel", for: .name)
            editor.routing.selectMode(.selectedApplications)
            let app = try ApplicationIdentity(
                kind: .application, displayName: "Browser", path: "/Applications/Browser.app")
            editor.routing.setApplications(ApplicationSelection([app]))

            await editor.save()

            let saved = try #require(environment.savedTunnels.first)
            #expect(saved.name.description == "Travel")
            #expect(saved.profile == profile)
            #expect(saved.routingPolicy.mode == .selectedApplications(ApplicationSelection([app])))
        }

        @Test
        func createsAnOutlineTunnelFromTextAndPreservesTheKeyInFormMode() async throws {
            let environment = TunnelEditorTestEnvironment()
            let editor = environment.newTunnelEditor()
            editor.showText()
            editor.setRawText(ProtocolFixtures.outline)
            #expect(editor.textIssues.isEmpty)
            #expect(editor.canSave)
            editor.showForm()
            #expect(editor.mode == .form)
            #expect(editor.protocolName == "Outline")
            #expect(!editor.usesWireGuardForm)
            #expect(editor.draft.peers.isEmpty)
            editor.setText("", for: .name)
            #expect(!editor.canSave)
            #expect(!editor.problems(for: .name).isEmpty)
            editor.setText("Travel", for: .name)
            editor.showText()
            #expect(editor.rawText == ProtocolFixtures.outline)

            await editor.save()

            let saved = try #require(environment.savedTunnels.first)
            #expect(saved.profile == TunnelProfile.parse(ProtocolFixtures.outline).profile)
            #expect(saved.routingPolicy.mode == .allTraffic)
        }

        @Test
        func keepsInvalidAccessKeysInTextMode() async {
            let environment = TunnelEditorTestEnvironment()
            let editor = environment.newTunnelEditor()
            editor.showText()
            editor.setRawText("ss://invalid")
            #expect(!editor.canSave)
            #expect(!editor.textIssues.isEmpty)

            editor.showForm()
            await editor.save()

            #expect(editor.mode == .text)
            #expect(editor.rawText == "ss://invalid")
            #expect(environment.savedTunnels.isEmpty)
        }

        @Test
        func neverConvertsAnInvalidOpenVPNProfileToWireGuard() {
            let editor = TunnelEditorTestEnvironment().newTunnelEditor()
            let text = ProtocolFixtures.openVPN + "\n" + WgQuickFixtures.minimal
            editor.showText()
            editor.setRawText(text)
            editor.showForm()

            #expect(editor.mode == .text)
            #expect(editor.rawText == text)
            #expect(!editor.canSave)
        }

        @Test
        func addsAndReplacesOpenVPNLoginWithoutExposingItInFormMode() async throws {
            let environment = TunnelEditorTestEnvironment()
            let editor = environment.newTunnelEditor()
            editor.showText()
            editor.setRawText(ProtocolFixtures.openVPN + "\nauth-user-pass")
            #expect(editor.canEnterOpenVPNLogin)
            #expect(!editor.canSave)
            #expect(!editor.updateOpenVPNLogin(username: "example", password: "one\ntwo"))

            #expect(editor.updateOpenVPNLogin(username: "example", password: "first"))
            #expect(editor.mode == .form)
            #expect(editor.protocolName == "OpenVPN")
            #expect(editor.serverEndpoint == "vpn.example.com:1194")
            #expect(editor.rawText.isEmpty)
            #expect(editor.canEnterOpenVPNLogin)
            #expect(editor.updateOpenVPNLogin(username: "example", password: "second"))
            await editor.save()

            let saved = try #require(environment.savedTunnels.first)
            #expect(!saved.profile.text.contains("first"))
            #expect(saved.profile.text.contains("<auth-user-pass>\nexample\nsecond\n</auth-user-pass>"))
        }

        @Test
        func returnsToTheWireGuardFormWhenTheProfileChanges() {
            let editor = TunnelEditorTestEnvironment().newTunnelEditor()
            editor.showText()
            editor.setRawText(ProtocolFixtures.outline)
            editor.showForm()
            editor.showText()
            editor.setRawText(WgQuickFixtures.minimal)

            editor.showForm()

            #expect(editor.usesWireGuardForm)
            #expect(editor.protocolName == "WireGuard")
            #expect(editor.draft.peers.count == 1)
        }
    }
#endif
