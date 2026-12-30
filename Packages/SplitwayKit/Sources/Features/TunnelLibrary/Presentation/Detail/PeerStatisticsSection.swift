import DesignSystemPresentation
import SwiftUI

struct PeerStatisticsSection: View {
    let peer: PeerStatisticsRow

    var body: some View {
        Section {
            IdentifierRow(Text("Public key", bundle: .module), identifier: peer.publicKey)
            if let endpoint = peer.endpoint {
                KeyValueRow(
                    Text("Endpoint", bundle: .module),
                    value: Text(verbatim: endpoint),
                    usesMonospacedValue: true
                )
            }
            if let activity = peer.activity {
                KeyValueRow(Text("Latest handshake", bundle: .module), value: activity.latestHandshake.text)
                TrafficRows(received: activity.receivedByteCount, sent: activity.transmittedByteCount)
            }
        } header: {
            Text("Peer", bundle: .module)
                .foregroundStyle(.supportingText)
        }
    }
}
