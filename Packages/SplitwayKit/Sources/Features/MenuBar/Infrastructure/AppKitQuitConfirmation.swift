import AppKit
import MenuBar

public struct AppKitQuitConfirmation: QuitConfirmation {
    public init() {}

    @MainActor
    public func decision(forActiveTunnelsNamed names: [String]) async -> QuitDecision {
        let alert = NSAlert()
        if names.count == 1, let name = names.first {
            alert.messageText = String(localized: "Disconnect “\(name)” before quitting?", bundle: .module)
            alert.informativeText = String(localized: "The tunnel keeps working after Splitway quits.", bundle: .module)
        } else {
            alert.messageText = String(localized: "Disconnect all VPNs before quitting?", bundle: .module)
            let list = names.formatted(.list(type: .and))
            alert.informativeText = String(localized: "\(list) will stay connected if you quit.", bundle: .module)
        }
        alert.addButton(withTitle: String(localized: "Disconnect and Quit", bundle: .module))
        alert.addButton(withTitle: String(localized: "Quit", bundle: .module))
        alert.addButton(withTitle: String(localized: "Cancel", bundle: .module))
        NSApplication.shared.activate()
        switch alert.runModal() {
        case .alertFirstButtonReturn: return .disconnectAndQuit
        case .alertSecondButtonReturn: return .quitKeepingConnection
        default: return .stay
        }
    }
}
