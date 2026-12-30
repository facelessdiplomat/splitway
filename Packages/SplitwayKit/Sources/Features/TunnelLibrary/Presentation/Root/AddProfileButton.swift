#if os(macOS)
    import SwiftUI

    struct AddProfileButton: View {
        let addition: TunnelAdditionOptions
        @State private var isPresented = false

        var body: some View {
            Button {
                isPresented = true
            } label: {
                Label {
                    Text("Add a VPN Profile", bundle: .module)
                } icon: {
                    Image(systemName: "plus")
                }
            }
            .help(Text("Add a VPN Profile", bundle: .module))
            .popover(isPresented: $isPresented, arrowEdge: .top) {
                ProfilePicker(addition: addition) {
                    isPresented = false
                }
                .frame(width: 332)
            }
        }
    }
#endif
