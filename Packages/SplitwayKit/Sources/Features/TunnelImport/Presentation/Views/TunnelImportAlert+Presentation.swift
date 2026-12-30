import SwiftUI

extension TunnelImportAlert {
    var title: Text {
        switch self {
        case .emptyClipboard: Text("Nothing to paste", bundle: .module)
        case .invalidOutlineClipboard: Text("No valid Outline key on the clipboard", bundle: .module)
        case .library: Text("Couldn’t import", bundle: .module)
        }
    }

    var message: Text {
        switch self {
        case .emptyClipboard:
            #if os(macOS)
                Text("Copy a configuration or an Outline access key and try again.", bundle: .module)
            #else
                Text("Copy a WireGuard configuration and try again.", bundle: .module)
            #endif
        case .invalidOutlineClipboard:
            Text("Copy a static ss:// key. Dynamic ssconf:// keys aren’t supported.", bundle: .module)
        case .library: Text("The tunnel storage couldn’t be read or written. Try again.", bundle: .module)
        }
    }
}
