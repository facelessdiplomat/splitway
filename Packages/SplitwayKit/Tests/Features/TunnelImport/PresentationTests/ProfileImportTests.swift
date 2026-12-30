#if os(macOS)
    import Foundation
    import Testing
    import TunnelConfigurationPresentation
    import TunnelConfigurationTestSupport
    import TunnelImport
    import UniformTypeIdentifiers

    @testable import TunnelImportPresentation

    @MainActor
    @Suite
    struct ProfileImportTests {
        @Test
        func pastesAnOutlineKeyWithoutSavingBeforeConfirmation() async throws {
            let flow = ImportTestFlow()
            let model = try flow.model(clipboard: "  \(ProtocolFixtures.outline)\n")

            await model.pasteOutlineKey()

            let preview = try #require(model.preview)
            #expect(preview.rows.map(\.protocolName) == ["Outline"])
            #expect(preview.rows.map(\.name) == ["Lab VPN"])
            #expect(try await flow.storedNames().isEmpty)
            await preview.confirm()
            #expect(try await flow.storedNames() == ["Lab VPN"])
        }

        @Test(arguments: [
            "   ", "ssconf://example.org", "ss://invalid", WgQuickFixtures.minimal, ProtocolFixtures.openVPN,
        ])
        func explainsWhenTheClipboardHasNoStaticOutlineKey(_ text: String) async throws {
            let model = try ImportTestFlow().model(clipboard: text)

            await model.pasteOutlineKey()

            #expect(model.alert == .invalidOutlineClipboard)
            #expect(model.preview == nil)
        }

        @Test
        func openVPNPickerKeepsLoginAndRejectsMislabeledFiles() async throws {
            let files = ImportFileBatch(
                payloads: [
                    .file(name: "Home.ovpn", contents: Data((ProtocolFixtures.openVPN + "\nauth-user-pass").utf8)),
                    .file(name: "Other.ovpn", contents: Data(WgQuickFixtures.minimal.utf8)),
                ],
                unreadableFileNames: []
            )
            let model = try ImportTestFlow().model(files: files)
            model.pickFiles(for: .openVPN)
            #expect(model.isPickingFiles)
            #expect(model.pickerFormat == .openVPN)

            await model.importFiles([], format: model.pickerFormat)

            let preview = try #require(model.preview)
            #expect(preview.rows.map(\.protocolName) == ["OpenVPN"])
            #expect(preview.failures.map(\.reason) == [.wrongFormat(.openVPN)])
            #expect(!preview.canImport)
            let row = try #require(preview.rows.first)
            preview.setCredentials(username: "user", password: "test", for: row)
            #expect(preview.canImport)
        }

        @Test
        func wireGuardPickerDoesNotAcceptAnOpenVPNLoginOrAnOutlineKey() async throws {
            let files = ImportFileBatch(
                payloads: [
                    .text(ProtocolFixtures.openVPN + "\nauth-user-pass"),
                    .text(ProtocolFixtures.outline),
                    .text(WgQuickFixtures.minimal),
                ],
                unreadableFileNames: []
            )
            let model = try ImportTestFlow().model(files: files)

            await model.importFiles([], format: .wireGuard)

            let preview = try #require(model.preview)
            #expect(preview.rows.map(\.protocolName) == ["WireGuard"])
            #expect(preview.failures.map(\.reason) == [.wrongFormat(.wireGuard), .wrongFormat(.wireGuard)])
        }

        @Test
        func cancelledPickerDoesNotRestrictExternalFilesOrTheNextGenericImport() async throws {
            let files = ImportFileBatch(payloads: [.text(ProtocolFixtures.outline)], unreadableFileNames: [])
            let model = try ImportTestFlow().model(files: files)
            model.pickFiles(for: .wireGuard)
            model.isPickingFiles = false

            await model.importFiles([])
            #expect(model.preview?.rows.map(\.protocolName) == ["Outline"])
            model.preview = nil
            model.pickFiles()
            #expect(model.pickerFormat == nil)
        }

        @Test
        func limitsFileTypesToOneFormatWithoutLosingSystemAssociations() {
            let otherType = UTType(importedAs: "com.example.custom-profile")
            let wireGuard = ImportableFileTypes.types(for: .wireGuard) { $0 == "conf" ? [otherType] : [.zip] }
            let openVPN = ImportableFileTypes.types(for: .openVPN) { $0 == "ovpn" ? [otherType] : [.zip] }

            #expect(wireGuard == [.wireGuardConfiguration, otherType])
            #expect(openVPN == [.openVPNConfiguration, otherType])
            #expect(ImportableFileTypes.allowedTypes(for: .wireGuard).contains(.wireGuardConfiguration))
            #expect(ImportableFileTypes.allowedTypes(for: .openVPN).contains(.openVPNConfiguration))
            #expect(ImportableFileTypes.allowedTypes(for: nil).contains(.outlineConfiguration))
            #expect(ImportableFileTypes.allowedTypes(for: nil).contains(.zip))
        }
    }
#endif
