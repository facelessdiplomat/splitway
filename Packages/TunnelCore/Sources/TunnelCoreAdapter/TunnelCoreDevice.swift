import Foundation
import TunnelCoreFramework
import TunnelEngine

final class TunnelCoreDevice: RunningTunnelInterfaceDevice {
    enum StatisticsFormat {
        case wireGuard
        case aggregate
    }

    private struct Counters: Decodable {
        let received: UInt64
        let sent: UInt64
    }

    private let statistics: StatisticsFormat
    private let handle: Int32

    init(handle: Int32, statistics: StatisticsFormat = .wireGuard) {
        self.statistics = statistics
        self.handle = handle
    }

    deinit {
        stop()
    }

    func apply(_ configuration: UAPIConfiguration) throws(TunnelEngineError) {
        let status = configuration.text.withCString { text in tc_tunnel_update_config(handle, text) }
        try TunnelEngineError.check(status)
    }

    func applyServiceRouting(_ translation: ServiceRoutingTranslation) throws(TunnelEngineError) {
        let document = try ServiceRoutingTranslationEncoder.document(for: translation)
        let status = document.withCString { text in tc_fd_tunnel_set_service_routing(handle, text) }
        try TunnelEngineError.check(status)
    }

    func runtimeStatistics() throws(TunnelEngineError) -> RuntimeStatistics {
        var response: UnsafeMutablePointer<CChar>?
        try TunnelEngineError.check(tc_tunnel_get_config(handle, &response))
        guard let response else { throw .internalFailure }
        defer { tc_free(response) }
        do {
            let text = String(cString: response)
            switch statistics {
            case .wireGuard:
                return try UAPIRuntimeStatisticsParser.parse(text)
            case .aggregate:
                let totals = try JSONDecoder().decode(Counters.self, from: Data(text.utf8))
                return RuntimeStatistics(receivedByteCount: totals.received, transmittedByteCount: totals.sent)
            }
        } catch {
            throw .unreadableStatistics
        }
    }

    func bumpSockets() throws(TunnelEngineError) {
        try TunnelEngineError.check(tc_tunnel_bump_sockets(handle))
    }

    func stop() {
        _ = tc_tunnel_stop(handle)
    }
}
