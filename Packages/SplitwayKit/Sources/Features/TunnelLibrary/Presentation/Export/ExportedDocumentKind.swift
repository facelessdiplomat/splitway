public enum ExportedDocumentKind: Sendable, Hashable {
    case configuration
    case openVPN
    case outline
    case archive

    init(configurationFileName: String) {
        if configurationFileName.hasSuffix(".ovpn") {
            self = .openVPN
        } else if configurationFileName.hasSuffix(".ss") {
            self = .outline
        } else {
            self = .configuration
        }
    }
}
