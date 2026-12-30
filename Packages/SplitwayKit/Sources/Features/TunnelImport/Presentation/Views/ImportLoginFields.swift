#if os(macOS)
    import DesignSystemPresentation
    import SwiftUI

    struct ImportLoginFields: View {
        let row: ImportPreviewRow
        let model: ImportPreviewModel
        @State private var username = ""
        @State private var password = ""

        var body: some View {
            VStack(alignment: .leading) {
                TextField(text: $username) {
                    Text("Username", bundle: .module)
                }
                .plainTextInput()
                .privacySensitive()
                SecureField(text: $password) {
                    Text("Password", bundle: .module)
                }
                Text("Credentials are stored in the Keychain and included in exports.", bundle: .module)
                    .font(.caption)
                    .foregroundStyle(.supportingText)
            }
            .onChange(of: username) { updateCredentials() }
            .onChange(of: password) { updateCredentials() }
        }

        private func updateCredentials() {
            model.setCredentials(username: username, password: password, for: row)
        }
    }
#endif
