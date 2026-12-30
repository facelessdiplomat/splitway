public enum TunnelAdditionMethod: Sendable, Hashable, CaseIterable {
    #if os(macOS)
        case importWireGuard
        case importOpenVPN
        case pasteOutlineKey

        public static let macOSMethods: [Self] = [
            .importWireGuard, .importOpenVPN, .pasteOutlineKey,
            .importFromFile, .pasteFromClipboard, .createFromScratch,
        ]
    #endif

    case importFromFile
    case pasteFromClipboard
    case scanQRCode
    case createFromScratch
}
