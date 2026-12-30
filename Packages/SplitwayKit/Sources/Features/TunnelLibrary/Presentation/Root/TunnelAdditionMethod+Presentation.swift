import SwiftUI

extension TunnelAdditionMethod {
    var label: Label<Text, Image> {
        Label {
            title
        } icon: {
            Image(systemName: systemImageName)
        }
    }

    var usesSystemPasteButton: Bool {
        #if os(iOS)
            self == .pasteFromClipboard
        #else
            false
        #endif
    }

    var keyboardShortcut: KeyboardShortcut? {
        switch self {
        case .importFromFile: Self.importShortcut
        case .pasteFromClipboard: KeyboardShortcut("v", modifiers: [.command, .shift])
        case .createFromScratch: KeyboardShortcut("n")
        case .scanQRCode: nil
        #if os(macOS)
            case .importWireGuard, .importOpenVPN, .pasteOutlineKey: nil
        #endif
        }
    }

    private static var importShortcut: KeyboardShortcut? {
        #if os(iOS)
            KeyboardShortcut("o", modifiers: [.command, .shift])
        #else
            KeyboardShortcut("o")
        #endif
    }

    var title: Text {
        switch self {
        #if os(macOS)
            case .importWireGuard: Text("WireGuard — Import .conf…", bundle: .module)
            case .importOpenVPN: Text("OpenVPN — Import .ovpn…", bundle: .module)
            case .pasteOutlineKey: Text("Outline — Paste ss:// Key", bundle: .module)
            case .importFromFile: Text("Import File or ZIP Archive…", bundle: .module)
            case .createFromScratch: Text("Create WireGuard Manually…", bundle: .module)
        #else
            case .importFromFile: Text("Import from file", bundle: .module)
            case .createFromScratch: Text("Create from scratch", bundle: .module)
        #endif
        case .pasteFromClipboard: Text("Paste from clipboard", bundle: .module)
        case .scanQRCode: Text("Scan QR code", bundle: .module)
        }
    }

    var systemImageName: String {
        switch self {
        #if os(macOS)
            case .importWireGuard: "shield.fill"
            case .importOpenVPN: "lock.fill"
            case .pasteOutlineKey: "key.fill"
        #endif
        case .importFromFile: "doc.badge.plus"
        case .pasteFromClipboard: "doc.on.clipboard"
        case .scanQRCode: "qrcode.viewfinder"
        case .createFromScratch: "square.and.pencil"
        }
    }
}
