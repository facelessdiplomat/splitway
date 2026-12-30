import SwiftUI

struct TunnelEditorFailureAlert: ViewModifier {
    let model: TunnelEditorModel

    func body(content: Content) -> some View {
        content.alert(
            title,
            isPresented: isShowingFailure,
            presenting: model.failure
        ) { _ in
            Button(role: .cancel) {
                model.dismissFailure()
            } label: {
                Text("OK", bundle: .module)
            }
        } message: { failure in
            switch failure {
            case .applicationConflict, .restarting(.applicationConflict):
                Text(
                    "A selected app already uses another VPN. Remove the app here or disconnect that VPN.",
                    bundle: .module)
            case .validationUnavailable:
                Text("Couldn’t check the active VPNs. Try saving again.", bundle: .module)
            case .routingRestoreFailed:
                Text(
                    "Couldn’t restore the previous app list. Reconnect the tunnel to reload its settings.",
                    bundle: .module)
            case .saving:
                Text("The tunnel storage couldn’t be read or written. Try again.", bundle: .module)
            case .restarting:
                Text("The tunnel was saved, but it couldn’t reconnect.", bundle: .module)
            }
        }
    }

    private var title: Text {
        switch model.failure {
        case .restarting: Text("Couldn’t reconnect", bundle: .module)
        case .applicationConflict: Text("App already assigned", bundle: .module)
        default: Text("Couldn’t save", bundle: .module)
        }
    }

    private var isShowingFailure: Binding<Bool> {
        Binding {
            model.failure != nil
        } set: { isPresented in
            if !isPresented {
                model.dismissFailure()
            }
        }
    }
}
