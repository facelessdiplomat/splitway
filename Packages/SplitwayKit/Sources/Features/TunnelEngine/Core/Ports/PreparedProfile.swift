import SharedKernel

public protocol PreparedProfile: Sendable {
    var interface: UserspaceNetworkInterface { get }
    var server: IPAddress { get }
    func startDevice(tunnelFileDescriptor: Int32) throws(TunnelEngineError) -> any RunningTunnelInterfaceDevice
    func startNetwork() throws(TunnelEngineError) -> any RunningUserspaceNetwork
}
