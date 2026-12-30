#if os(macOS)
    import DesignSystemPresentation
    import SwiftUI

    struct ProfileSection: View {
        let model: TunnelEditorModel
        @State private var isEnteringLogin = false

        var body: some View {
            Section {
                if let protocolName = model.protocolName {
                    KeyValueRow(Text("Protocol", bundle: .module), value: Text(verbatim: protocolName))
                }
                if model.mode == .form, let endpoint = model.serverEndpoint {
                    KeyValueRow(Text("Endpoint", bundle: .module), value: Text(verbatim: endpoint))
                }
                if model.canEnterOpenVPNLogin {
                    Button {
                        isEnteringLogin = true
                    } label: {
                        Text("Enter OpenVPN credentials…", bundle: .module)
                    }
                    .sheet(isPresented: $isEnteringLogin) {
                        OpenVPNLoginView(model: model)
                    }
                }
            } footer: {
                if model.mode == .form && !model.usesWireGuardForm {
                    Text("Text mode shows the full configuration, including secrets.", bundle: .module)
                } else if model.isNewTunnel {
                    Text(
                        "In Text mode, paste a WireGuard or OpenVPN profile or an Outline access key.", bundle: .module)
                }
            }
        }
    }
#endif
