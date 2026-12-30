import Observation
import TunnelConfiguration
import TunnelConnection
import TunnelEngine
import TunnelLibrary

@MainActor
@Observable
public final class TunnelDetailModel {
    public private(set) var peers: [PeerStatisticsRow] = []
    public private(set) var statisticsProblem: RuntimeStatisticsError?
    public private(set) var hasUnansweredFirstHandshake = false
    public private(set) var tunnelActivity: RuntimeStatistics?

    private let tunnelID: TunnelIdentifier
    private let configuredPeers: [PeerConfiguration]?
    private let polling: TunnelStatisticsPolling

    public init(tunnel: Tunnel, polling: TunnelStatisticsPolling) {
        tunnelID = tunnel.id
        switch tunnel.profile {
        case .wireGuard(let configuration):
            configuredPeers = configuration.peers
        case .openVPN, .outline:
            configuredPeers = nil
        }
        self.polling = polling
        show(nil)
    }

    public func trackStatistics(isTunnelRunning: Bool) async {
        guard isTunnelRunning else {
            show(nil)
            return
        }
        for await _ in polling.ticker.ticks() {
            await refreshStatistics()
        }
    }

    public func refreshStatistics() async {
        let outcome: Result<RuntimeStatistics, RuntimeStatisticsError>
        do {
            outcome = .success(try await polling.fetchStatistics.execute(for: tunnelID))
        } catch {
            outcome = .failure(error)
        }
        guard !Task.isCancelled else { return }
        switch outcome {
        case .success(let statistics):
            show(statistics)
        case .failure(let problem):
            show(nil, problem: problem)
        }
    }

    private func show(_ statistics: RuntimeStatistics?, problem: RuntimeStatisticsError? = nil) {
        statisticsProblem = problem
        guard let configuredPeers else {
            tunnelActivity = statistics
            return
        }
        let now = polling.clock.now()
        hasUnansweredFirstHandshake = statistics?.hasUnansweredFirstHandshake ?? false
        peers = configuredPeers.map { peer in
            let peerStatistics = statistics?.peers.first { reported in reported.publicKey == peer.publicKey }
            return PeerStatisticsRow(peer: peer, statistics: peerStatistics, now: now)
        }
    }
}
