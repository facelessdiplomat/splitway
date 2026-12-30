#if os(macOS)
    import DesignSystemPresentation
    import SwiftUI

    struct OpenVPNLoginView: View {
        let model: TunnelEditorModel
        @Environment(\.dismiss) private var dismiss
        @State private var username = ""
        @State private var password = ""
        @State private var hasFailed = false

        var body: some View {
            NavigationStack {
                Form {
                    Section {
                        TextField(text: $username) {
                            Text("Username", bundle: .module)
                        }
                        .plainTextInput()
                        .privacySensitive()
                        SecureField(text: $password) {
                            Text("Password", bundle: .module)
                        }
                    } footer: {
                        if hasFailed {
                            Text("Check the profile and enter each value on a single line.", bundle: .module)
                                .foregroundStyle(.red)
                        } else {
                            Text("Credentials are stored in the Keychain and included in exports.", bundle: .module)
                        }
                    }
                }
                .formStyle(.grouped)
                .navigationTitle(Text("OpenVPN credentials", bundle: .module))
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button {
                            dismiss()
                        } label: {
                            Text("Cancel", bundle: .module)
                        }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(action: apply) {
                            Text("Apply", bundle: .module)
                        }
                        .disabled(username.isEmpty || password.isEmpty)
                    }
                }
            }
            .interactiveDismissDisabled()
        }

        private func apply() {
            if model.updateOpenVPNLogin(username: username, password: password) {
                dismiss()
            } else {
                hasFailed = true
            }
        }
    }
#endif
