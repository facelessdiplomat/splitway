import AppRouting
import DesignSystemPresentation
import SwiftUI

public struct RoutingSection: View {
    private let model: RoutingSectionModel
    private let excludesPrivateNetworks: Binding<Bool>?
    private let chooseApplications: (@MainActor () -> Void)?
    private let chooseServices: (@MainActor () -> Void)?

    public init(
        model: RoutingSectionModel,
        excludesPrivateNetworks: Binding<Bool>?,
        chooseApplications: (@MainActor () -> Void)? = nil,
        chooseServices: (@MainActor () -> Void)? = nil
    ) {
        self.model = model
        self.excludesPrivateNetworks = excludesPrivateNetworks
        self.chooseApplications = chooseApplications
        self.chooseServices = chooseServices
    }

    public var body: some View {
        Section {
            Picker(selection: mode) {
                ForEach(model.availableModes, id: \.self) { mode in
                    mode.title.tag(mode)
                }
            } label: {
                #if os(macOS)
                    Text("VPN role", bundle: .module)
                #else
                    Text("Through the tunnel", bundle: .module)
                #endif
            }
            RoutingSelectionSummary(model: model)
            if let chooseApplications {
                Button(action: chooseApplications) {
                    Text("Choose Apps…", bundle: .module)
                }
            }
            if let chooseServices {
                Button(action: chooseServices) {
                    Text("Choose Services…", bundle: .module)
                }
            }
            if let excludesPrivateNetworks {
                Toggle(isOn: excludesPrivateNetworks) {
                    Text("Exclude private networks", bundle: .module)
                }
            }
            if model.offersUnavailableTunnelChoice {
                Toggle(isOn: blocksWhenTunnelUnavailable) {
                    Text("Block traffic when the tunnel is unavailable", bundle: .module)
                }
            }
        } header: {
            Text("Routing", bundle: .module)
                .foregroundStyle(.supportingText)
        } footer: {
            #if os(macOS)
                model.selectedMode.routingExplanation
            #endif
        }
    }

    private var mode: Binding<RoutingModeKind> {
        Binding {
            model.selectedMode
        } set: { mode in
            model.selectMode(mode)
        }
    }

    private var blocksWhenTunnelUnavailable: Binding<Bool> {
        Binding {
            model.blocksWhenTunnelUnavailable
        } set: { blocks in
            model.setBlocksWhenTunnelUnavailable(blocks)
        }
    }
}
