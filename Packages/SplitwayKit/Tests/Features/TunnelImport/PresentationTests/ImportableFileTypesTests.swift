import Testing
import TunnelConfiguration
import TunnelConfigurationPresentation
import UniformTypeIdentifiers

@testable import TunnelImportPresentation

@Suite
struct ImportableFileTypesTests {
    @Test
    func acceptsTheTypeAnotherAppDeclaresForConfigurationFiles() {
        let typeOfAnotherApp = UTType(importedAs: "com.example.proxy-profile")

        let types = ImportableFileTypes.types { fileExtension in fileExtension == "conf" ? [typeOfAnotherApp] : [] }

        #expect(types.contains(typeOfAnotherApp))
        #expect(types.contains(.wireGuardConfiguration))
    }

    @Test
    func listsEveryTypeOnce() {
        let types = ImportableFileTypes.types { _ in [.wireGuardConfiguration, .plainText] }

        #if os(macOS)
            #expect(
                Set(types) == [.wireGuardConfiguration, .openVPNConfiguration, .outlineConfiguration, .zip, .plainText])
            #expect(types.count == 5)
        #else
            #expect(Set(types) == [.wireGuardConfiguration, .zip, .plainText])
            #expect(types.count == 3)
        #endif
    }

    @Test(arguments: TunnelProfile.fileExtensions)
    func acceptsTheTypeThisSystemAssignsToConfigurationFiles(_ fileExtension: String) throws {
        let systemType = try #require(UTType(filenameExtension: fileExtension))

        #expect(ImportableFileTypes.types().contains(systemType))
    }
}
