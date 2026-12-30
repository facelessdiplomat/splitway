#if os(macOS)
    import DesignSystemPresentation
    import SwiftUI

    struct ProfilePicker: View {
        let addition: TunnelAdditionOptions
        var onSelect: () -> Void = {}
        @State private var hovered: TunnelAdditionMethod?

        var body: some View {
            VStack(alignment: .leading, spacing: 6) {
                Text("Add a VPN Profile", bundle: .module)
                    .font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)
                    .padding(.bottom, 6)
                ForEach(addition.methods, id: \.self) { method in
                    if let shortcut = method.profileShortcut {
                        action(method) {
                            profileLabel(shortcut, method: method)
                        }
                    }
                }
                Divider().padding(.vertical, 4)
                ForEach(addition.methods.filter { !$0.isProfileShortcut }, id: \.self) { method in
                    action(method) {
                        HStack(spacing: 10) {
                            Image(systemName: method.systemImageName)
                                .frame(width: 20)
                                .foregroundStyle(.tint)
                            method.title
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                    }
                }
            }
            .padding(18)
        }

        private func profileLabel(_ shortcut: ProfileShortcut, method: TunnelAdditionMethod) -> some View {
            HStack(spacing: 12) {
                Image(systemName: method.systemImageName)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .background(shortcut.color.gradient, in: RoundedRectangle(cornerRadius: 9))
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: shortcut.name)
                        .font(.headline)
                    shortcut.action
                        .font(.subheadline)
                        .foregroundStyle(.supportingText)
                }
                Spacer(minLength: 6)
                Image(systemName: method == .pasteOutlineKey ? "doc.on.clipboard" : "folder")
                    .foregroundStyle(.supportingText)
            }
            .padding(11)
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12))
        }

        private func action<Label: View>(
            _ method: TunnelAdditionMethod, @ViewBuilder label: () -> Label
        ) -> some View {
            Button {
                onSelect()
                addition.add(method)
            } label: {
                label()
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(method.title)
            .background(Color.accentColor.opacity(hovered == method ? 0.13 : 0), in: RoundedRectangle(cornerRadius: 12))
            .onHover { inside in
                if inside {
                    hovered = method
                } else if hovered == method {
                    hovered = nil
                }
            }
        }
    }
#endif
