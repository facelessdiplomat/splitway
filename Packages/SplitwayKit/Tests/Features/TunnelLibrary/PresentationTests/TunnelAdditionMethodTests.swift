#if os(macOS)
    import Testing

    @testable import TunnelLibraryPresentation

    @Suite
    struct TunnelAdditionMethodTests {
        @Test
        func listsThreeProtocolsBeforeGeneralActionsOnMac() {
            let methods = TunnelAdditionMethod.macOSMethods

            #expect(methods.filter(\.isProfileShortcut) == [.importWireGuard, .importOpenVPN, .pasteOutlineKey])
            #expect(
                methods.filter { !$0.isProfileShortcut } == [.importFromFile, .pasteFromClipboard, .createFromScratch])
            #expect(methods.prefix(3).allSatisfy { $0.isProfileShortcut })
            #expect(
                methods.filter { $0.keyboardShortcut != nil } == [
                    .importFromFile, .pasteFromClipboard, .createFromScratch,
                ])
        }
    }
#endif
