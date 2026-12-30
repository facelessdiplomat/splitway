import Synchronization
import TunnelLibrary

public final class ConnectionCoordinator: Sendable {
    let applications: ApplicationConnections?
    private let controller: any SystemTunnelController
    private struct Intent {
        var sequence: UInt64 = 0
        var tunnel: TunnelIdentifier?
    }

    private let latestIntent = Mutex(Intent())
    private let operations = ConnectionOperationQueue()

    public init(controller: any SystemTunnelController, applications: ApplicationConnections? = nil) {
        self.applications = applications
        self.controller = controller
    }

    public nonisolated(nonsending) func activate(_ tunnel: Tunnel) async throws(ConnectionFailure) {
        if let applications, tunnel.routingPolicy.mode.kind == .selectedApplications {
            try await applications.activate(tunnel)
            return
        }
        let intent = registerIntent(tunnel.id)
        await operations.enter()
        let outcome = await activationOutcome(of: tunnel, for: intent)
        latestIntent.withLock { latest in
            if latest.sequence == intent { latest.tunnel = nil }
        }
        await operations.leave()
        try outcome.get()
    }

    public nonisolated(nonsending) func deactivate(_ id: TunnelIdentifier) async throws(ConnectionFailure) {
        applications?.cancelStart(id)
        let cancelled = latestIntent.withLock { latest in
            guard latest.tunnel == id else { return false }
            latest.sequence += 1
            latest.tunnel = nil
            return true
        }
        await operations.enter()
        let status = await controller.currentStatus()
        let isPrimary = await controller.installedTunnel() == id && (status.isActive || cancelled)
        if isPrimary { await controller.stop() }
        await operations.leave()
        if !isPrimary { try await applications?.deactivate(id) }
    }

    public nonisolated(nonsending) func deactivate() async {
        let intent = registerIntent(nil)
        await operations.enter()
        if isLatest(intent) {
            await applications?.stop()
            await controller.stop()
        }
        await operations.leave()
    }

    private nonisolated(nonsending) func activationOutcome(
        of tunnel: Tunnel,
        for intent: UInt64
    ) async -> Result<Void, ConnectionFailure> {
        do {
            try await performActivation(of: tunnel, for: intent)
            return .success(())
        } catch {
            return .failure(error)
        }
    }

    private nonisolated(nonsending) func performActivation(
        of tunnel: Tunnel,
        for intent: UInt64
    ) async throws(ConnectionFailure) {
        guard isLatest(intent) else { return }
        let status = await controller.currentStatus()
        let installedTunnel = await controller.installedTunnel()
        guard isLatest(intent) else { return }
        if installedTunnel == tunnel.id, status.isActive { return }
        if status.isActive {
            await controller.stop()
            guard isLatest(intent) else { return }
        }
        try await controller.install(tunnel)
        guard isLatest(intent) else { return }
        try await controller.start()
    }

    private func registerIntent(_ tunnel: TunnelIdentifier?) -> UInt64 {
        latestIntent.withLock { latest in
            latest.sequence += 1
            latest.tunnel = tunnel
            return latest.sequence
        }
    }

    private func isLatest(_ intent: UInt64) -> Bool {
        latestIntent.withLock { latest in latest.sequence == intent }
    }
}
