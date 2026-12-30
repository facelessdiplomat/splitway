import TunnelLibraryPresentation

extension AppComposition {
    static var additionMethods: [TunnelAdditionMethod] {
        #if os(iOS)
            [.importFromFile, .scanQRCode, .pasteFromClipboard, .createFromScratch]
        #else
            TunnelAdditionMethod.macOSMethods
        #endif
    }

    func add(_ method: TunnelAdditionMethod) {
        switch method {
        #if os(macOS)
            case .importWireGuard:
                tunnelImport.pickFiles(for: .wireGuard)
            case .importOpenVPN:
                tunnelImport.pickFiles(for: .openVPN)
            case .pasteOutlineKey:
                Task.immediate { await tunnelImport.pasteOutlineKey() }
        #endif
        case .importFromFile:
            tunnelImport.pickFiles()
        case .pasteFromClipboard:
            Task.immediate { await tunnelImport.importClipboard() }
        case .scanQRCode:
            tunnelImport.scanQRCode()
        case .createFromScratch:
            tunnelEditor.createTunnel()
        }
    }

    func paste(_ texts: [String]) {
        Task.immediate { await tunnelImport.importPastedTexts(texts) }
    }
}
