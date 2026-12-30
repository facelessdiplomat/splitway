import UniformTypeIdentifiers

extension UTType {
    public static let wireGuardConfiguration = UTType(importedAs: "com.wireguard.config", conformingTo: .plainText)
    public static let openVPNConfiguration = UTType(importedAs: "net.openvpn.profile", conformingTo: .plainText)
    public static let outlineConfiguration = UTType(importedAs: "org.getoutline.access-key", conformingTo: .plainText)
}
