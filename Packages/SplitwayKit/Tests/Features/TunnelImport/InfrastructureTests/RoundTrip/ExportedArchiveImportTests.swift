import Foundation
import Testing
import TunnelConfiguration
import TunnelConfigurationTestSupport
import TunnelImport
import TunnelImportInfrastructure
import TunnelLibrary
import TunnelLibraryInfrastructure
import TunnelLibraryTestSupport

@Suite
struct ExportedArchiveImportTests {
    @Test
    func importsAnExportedArchiveWithoutLosingAnything() async throws {
        let exportingRecords = InMemoryTunnelRecordRepository()
        let exportingSecrets = InMemoryTunnelSecretStore()
        let create = CreateTunnelUseCase(records: exportingRecords, secrets: exportingSecrets)
        let expected = try await createTunnels(using: create)
        let archive = try await ExportTunnelsUseCase(
            records: exportingRecords,
            secrets: exportingSecrets,
            archiveWriter: ZIPArchiveWriter()
        ).exportAll()

        let preview = try await PrepareImportUseCase(
            records: InMemoryTunnelRecordRepository(),
            secrets: InMemoryTunnelSecretStore(),
            archiveReader: ZIPArchiveReader(),
            fallbackNames: ImportFallbackNames(pastedText: .untitled, scannedCode: .untitled)
        ).execute([.file(name: "Splitway Tunnels.zip", contents: archive.contents)])

        #expect(preview.candidates.map(\.profile) == expected.map(\.profile))
        #expect(
            preview.candidates.map(\.proposedName.description)
                == expected.map { $0.name.description.replacingOccurrences(of: "/", with: "-") })
        #expect(preview.failures.isEmpty)
    }

    private func createTunnels(using create: CreateTunnelUseCase) async throws -> [Tunnel] {
        let office = try await create.execute(
            name: TunnelName("Office"),
            configuration: try configuration(WgQuickFixtures.full)
        )
        let lab = try await create.execute(
            name: TunnelName("Lab/Prague"),
            configuration: try configuration(WgQuickFixtures.multiplePeers)
        )
        var expected = [office, lab]
        #if os(macOS)
            for (name, text) in [("Work", ProtocolFixtures.openVPN), ("Edge", ProtocolFixtures.outline)] {
                let profile = try #require(TunnelProfile.parse(text).profile)
                expected.append(try await create.execute(name: TunnelName(name), profile: profile))
            }
        #endif
        return expected
    }

    private func configuration(_ text: String) throws -> TunnelConfiguration {
        try #require(WgQuickConfigurationParser.parse(text).configuration)
    }
}
