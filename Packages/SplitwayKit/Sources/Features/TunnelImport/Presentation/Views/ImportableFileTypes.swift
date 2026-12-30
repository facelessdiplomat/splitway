import TunnelConfiguration
import TunnelConfigurationPresentation
import TunnelImport
import UniformTypeIdentifiers

enum ImportableFileTypes {
    private static let allProfiles = types()
    private static let wireGuard = types(for: .wireGuard)
    private static let openVPN = types(for: .openVPN)

    static func allowedTypes(for format: ImportFileFormat?) -> [UTType] {
        switch format {
        case .wireGuard: wireGuard
        case .openVPN: openVPN
        case nil: allProfiles
        }
    }

    static func types(
        for format: ImportFileFormat? = nil,
        declaredForExtension declaredTypes: (String) -> [UTType] = { fileExtension in
            var declared = UTType.types(tag: fileExtension, tagClass: .filenameExtension, conformingTo: nil)
            if let preferred = UTType(filenameExtension: fileExtension) { declared.append(preferred) }
            return declared
        }
    ) -> [UTType] {
        var types: [UTType]
        let additionalTypes: [UTType]
        switch format {
        case .wireGuard:
            types = [.wireGuardConfiguration]
            additionalTypes = declaredTypes("conf")
        case .openVPN:
            types = [.openVPNConfiguration]
            additionalTypes = declaredTypes("ovpn")
        case nil:
            types = [.wireGuardConfiguration]
            #if os(macOS)
                types += [.openVPNConfiguration, .outlineConfiguration]
            #endif
            additionalTypes = TunnelProfile.fileExtensions.flatMap(declaredTypes) + [.zip, .plainText]
        }
        for type in additionalTypes where !types.contains(type) {
            types.append(type)
        }
        return types
    }
}
