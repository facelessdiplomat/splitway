import AppRoutingPresentation
import DesignSystemPresentation
import SwiftUI
import TunnelConnectionPresentation

struct TunnelDetailView: View {
    let row: TunnelRow
    let primaryName: String?
    let model: TunnelDetailModel?
    let toggleConnection: @MainActor () -> Void

    var body: some View {
        Form {
            Section {
                TunnelConnectionToggle(row: row, toggleConnection: toggleConnection) {
                    Text("Connection", bundle: .module)
                }
                HStack {
                    Text("Status", bundle: .module)
                    Spacer()
                    StatusBadge(row.status.title, tone: row.status.tone)
                }
                .alignmentGuide(.listRowSeparatorLeading) { dimensions in dimensions[.leading] }
                if let connectedSince = row.status.connectedSince {
                    KeyValueRow(Text("Connected for", bundle: .module), value: Text(connectedSince, style: .timer))
                }
                #if os(macOS)
                    if let protocolName = row.protocolName {
                        KeyValueRow(Text("Protocol", bundle: .module), value: Text(verbatim: protocolName))
                    }
                    if let endpoint = row.serverEndpoint {
                        KeyValueRow(
                            Text("Endpoint", bundle: .module),
                            value: Text(verbatim: endpoint),
                            usesMonospacedValue: true
                        )
                    }
                #endif
                if let routingMode = row.routingMode {
                    KeyValueRow(Text("Routing", bundle: .module), value: routingMode.title)
                }
                #if os(macOS)
                    if row.routingMode == .selectedApplications {
                        KeyValueRow(Text("Unassigned apps", bundle: .module), value: unassignedAppsRoute)
                    }
                #endif
                if let activity = model?.tunnelActivity {
                    TrafficRows(received: activity.receivedByteCount, sent: activity.transmittedByteCount)
                }
            } footer: {
                #if os(macOS)
                    row.routingMode?.routingExplanation
                #endif
                if model?.statisticsProblem != nil {
                    Text("Statistics are unavailable right now.", bundle: .module)
                }
            }
            if model?.hasUnansweredFirstHandshake == true {
                Section {
                    UnansweredHandshakeWarning()
                }
            }
            if let failure = row.status.failure {
                Section {
                    VStack(alignment: .leading) {
                        Text(failure.explanation.title)
                            .font(.headline)
                        Text(failure.explanation.message)
                            .foregroundStyle(.supportingText)
                    }
                }
            }
            if !row.routedApplicationNames.isEmpty {
                Section {
                    ForEach(Array(row.routedApplicationNames.enumerated()), id: \.offset) { _, name in
                        Text(verbatim: name)
                    }
                } header: {
                    Text("Apps through the tunnel", bundle: .module)
                }
            }
            if !row.routedServiceNames.isEmpty {
                Section {
                    ForEach(Array(row.routedServiceNames.enumerated()), id: \.offset) { _, name in
                        Text(verbatim: name)
                    }
                } header: {
                    Text("Services through the tunnel", bundle: .module)
                }
            }
            ForEach(model?.peers ?? []) { peer in
                PeerStatisticsSection(peer: peer)
            }
        }
        .formStyle(.grouped)
        .navigationTitle(Text(verbatim: row.name))
    }

    private var unassignedAppsRoute: Text {
        guard let primaryName else { return Text("Direct connection", bundle: .module) }
        return Text(verbatim: primaryName)
    }
}
