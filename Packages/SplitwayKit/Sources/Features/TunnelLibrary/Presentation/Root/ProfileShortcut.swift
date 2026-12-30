#if os(macOS)
    import SwiftUI

    struct ProfileShortcut {
        let name: String
        let action: Text
        let color: Color
    }

    extension TunnelAdditionMethod {
        var isProfileShortcut: Bool { profileShortcut != nil }

        var profileShortcut: ProfileShortcut? {
            switch self {
            case .importWireGuard:
                ProfileShortcut(
                    name: "WireGuard", action: Text("Choose a .conf file", bundle: .module), color: .blue)
            case .importOpenVPN:
                ProfileShortcut(
                    name: "OpenVPN", action: Text("Choose an .ovpn file", bundle: .module), color: .teal)
            case .pasteOutlineKey:
                ProfileShortcut(
                    name: "Outline", action: Text("Paste a static ss:// access key", bundle: .module), color: .purple)
            case .importFromFile, .pasteFromClipboard, .createFromScratch, .scanQRCode:
                nil
            }
        }
    }
#endif
