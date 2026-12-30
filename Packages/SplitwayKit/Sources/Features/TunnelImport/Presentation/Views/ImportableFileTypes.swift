import TunnelConfiguration
import TunnelConfigurationPresentation
import UniformTypeIdentifiers

enum ImportableFileTypes {
    static func types(
        declaredForExtension declaredTypes: (String) -> [UTType] = { fileExtension in
            var declared = UTType.types(tag: fileExtension, tagClass: .filenameExtension, conformingTo: nil)
            if let preferred = UTType(filenameExtension: fileExtension) { declared.append(preferred) }
            return declared
        }
    ) -> [UTType] {
        var types: [UTType] = [.wireGuardConfiguration]
        #if os(macOS)
            types += [.openVPNConfiguration, .outlineConfiguration]
        #endif
        let declared = TunnelProfile.fileExtensions.flatMap(declaredTypes)
        for type in declared + [.zip, .plainText] where !types.contains(type) {
            types.append(type)
        }
        return types
    }
}
