#if os(macOS)
    import Foundation
    import SharedKernel
    import TunnelConfiguration
    import TunnelCoreFramework
    import TunnelEngine

    final class TunnelCorePreparedProfile: PreparedProfile {
        private struct Settings: Decodable {
            let addresses: [String]
            let dns: [String]
            let mtu: Int
            let server: String
        }

        private let handle: Int32
        let server: IPAddress
        let interface: UserspaceNetworkInterface

        init(handle: Int32, settings: String) throws {
            let decoded = try JSONDecoder().decode(Settings.self, from: Data(settings.utf8))
            server = try IPAddress(decoded.server)
            interface = UserspaceNetworkInterface(
                addresses: try decoded.addresses.map { try IPAddress($0) },
                dnsServers: try decoded.dns.map { try IPAddress($0) },
                mtu: try MTU(decoded.mtu))
            self.handle = handle
        }

        deinit {
            _ = tc_profile_discard(handle)
        }

        func startDevice(tunnelFileDescriptor: Int32) throws(TunnelEngineError) -> any RunningTunnelInterfaceDevice {
            guard tunnelFileDescriptor >= 0 else { throw .tunnelInterfaceUnavailable }
            return TunnelCoreDevice(handle: try attach(to: tunnelFileDescriptor), statistics: .aggregate)
        }

        func startNetwork() throws(TunnelEngineError) -> any RunningUserspaceNetwork {
            TunnelCoreUserspaceNetwork(handle: try attach(to: -1), statistics: .aggregate)
        }

        private func attach(to descriptor: Int32) throws(TunnelEngineError) -> Int32 {
            var running: Int32 = 0
            try TunnelEngineError.check(tc_profile_attach(handle, descriptor, &running))
            return running
        }
    }
#endif
