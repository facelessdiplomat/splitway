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
            #if os(macOS)
                EmptyView()
            #else
                TunnelAdditionButtons(addition: addition)
                    .buttonStyle(.bordered)
            #endif
        }
    }

    private var importHint: Text {
        #if os(macOS)
            Text("You can also drop .conf, .ovpn, .ss or .zip files here.", bundle: .module)
        #else
            Text("Import a WireGuard configuration to get started.", bundle: .module)
        #endif
    }
}
