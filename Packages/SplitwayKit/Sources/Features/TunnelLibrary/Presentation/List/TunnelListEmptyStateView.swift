import DesignSystemPresentation
import SwiftUI

struct TunnelListEmptyStateView: View {
    let addition: TunnelAdditionOptions

    var body: some View {
        EmptyStateView(
            Text("No tunnels yet", bundle: .module),
            systemImage: "network",
            message: importHint
        ) {
            TunnelAdditionButtons(addition: addition)
                .buttonStyle(.bordered)
        }
    }

    private var importHint: Text {
        #if os(macOS)
            Text("Import a WireGuard or OpenVPN profile, or paste an Outline access key.", bundle: .module)
        #else
            Text("Import a WireGuard configuration to get started.", bundle: .module)
        #endif
    }
}
