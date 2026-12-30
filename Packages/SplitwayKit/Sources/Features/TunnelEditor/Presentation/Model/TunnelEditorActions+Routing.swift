import TunnelConnection
import TunnelLibrary

extension TunnelEditorActions {
    func prepare(_ change: TunnelEditorConnectionChange, for proposed: Tunnel) async throws(TunnelEditorFailure) -> Bool
    {
        switch change {
        case .keepingConnection:
            return true
        case .restartingConnection:
            do {
                try await activateTunnel.validate(proposed)
                return true
            } catch {
                throw error == .applicationConflict ? .applicationConflict : .validationUnavailable
            }
        case .applyingRoutingPolicy:
            do {
                try await applyRoutingPolicy.execute(proposed)
                return true
            } catch .applicationConflict {
                throw .applicationConflict
            } catch {
                return false
            }
        }
    }

    func save(
        _ proposed: Tunnel, replacing previous: Tunnel, change: TunnelEditorConnectionChange
    ) async throws(TunnelEditorFailure) -> Tunnel {
        let saved: Tunnel
        do {
            saved = try await updateTunnel.execute(
                id: proposed.id,
                profile: proposed.profile,
                routingPolicy: proposed.routingPolicy,
                name: proposed.name == previous.name ? nil : proposed.name)
        } catch {
            if case .applyingRoutingPolicy = change {
                do {
                    try await applyRoutingPolicy.execute(previous)
                } catch {
                    throw .routingRestoreFailed
                }
            }
            throw .saving(error)
        }
        if case .restartingConnection = change {
            try await restart(saved)
        }
        return saved
    }

    private func restart(_ tunnel: Tunnel) async throws(TunnelEditorFailure) {
        do {
            try await deactivateTunnel.execute(tunnel.id)
            try await activateTunnel.execute(tunnel)
        } catch {
            throw .restarting(error)
        }
    }
}
