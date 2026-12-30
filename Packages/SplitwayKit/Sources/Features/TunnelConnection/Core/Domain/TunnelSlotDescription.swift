import TunnelLibrary

public enum TunnelSlotDescription {
    public static func serverAddress(for tunnel: Tunnel) -> String {
        tunnel.profile.endpoint?.description ?? tunnel.name.description
    }
}
