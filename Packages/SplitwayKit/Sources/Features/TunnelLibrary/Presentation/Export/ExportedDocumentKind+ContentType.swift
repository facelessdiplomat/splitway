import TunnelConfigurationPresentation
import UniformTypeIdentifiers

extension ExportedDocumentKind {
    var contentType: UTType {
        switch self {
        case .configuration: .wireGuardConfiguration
        case .openVPN: .openVPNConfiguration
        case .outline: .outlineConfiguration
        case .archive: .zip
        }
    }
}
