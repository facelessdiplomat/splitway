import AppRouting
import Foundation
import ProviderMessaging
import Synchronization
import TunnelLibrary

public actor ApplicationConnections {
    let controller: any SystemTunnelController
    let messenger: any ProviderMessenger
    private let operations = ConnectionOperationQueue()
    private let pending = Mutex<[TunnelIdentifier: UUID]>([:])
    private var known: [TunnelIdentifier] = []
    private var revision = 0

    public init(controller: any SystemTunnelController, messenger: any ProviderMessenger) {
        self.controller = controller
        self.messenger = messenger
    }

    nonisolated(nonsending) func activate(_ tunnel: Tunnel) async throws(ConnectionFailure) {
        let intent = UUID()
        pending.withLock { $0[tunnel.id] = intent }
        defer {
            pending.withLock { starts in
                if starts[tunnel.id] == intent { starts[tunnel.id] = nil }
            }
        }
        try await operations.perform { () throws(ConnectionFailure) in
            try await self.start(tunnel, intent: intent)
        }
    }

    nonisolated func cancelStart(_ id: TunnelIdentifier) {
        pending.withLock { $0[id] = nil }
    }

    func validate(_ tunnel: Tunnel) async throws(ConnectionFailure) {
        guard tunnel.routingPolicy.mode.kind == .selectedApplications,
            await controller.currentStatus().isActive
        else { return }
        let profiles = try await request(.activeProfiles)
        try checkSelection(of: tunnel, among: profiles)
    }

    func deactivate(_ id: TunnelIdentifier) async throws(ConnectionFailure) {
        try await operations.perform { () throws(ConnectionFailure) in
            try await self.remove(id)
        }
    }

    func stop() async {
        pending.withLock { $0.removeAll() }
        await operations.enter()
        await controller.stop()
        remember([])
        await operations.leave()
    }

    func update(_ tunnel: Tunnel) async throws(RoutingPolicyApplicationError) {
        do {
            try await operations.perform { () throws(ConnectionFailure) in
                let member = TunnelProviderConfiguration(tunnelID: tunnel.id, routingPolicy: tunnel.routingPolicy)
                _ = try await self.change(.updateProfile(member)) { $0.contains(member) }
            }
        } catch .applicationConflict {
            throw .applicationConflict
        } catch .extensionUnavailable {
            throw .providerUnreachable
        } catch {
            throw .rejected
        }
    }

    func contains(_ id: TunnelIdentifier) async -> Bool {
        if pending.withLock({ $0[id] != nil }) { return true }
        let status = await controller.currentStatus()
        guard status.isActive else { return false }
        if status == .connecting, known.count == 1 { return known.contains(id) }
        guard let profiles = try? await request(.activeProfiles) else { return true }
        return profiles.contains { $0.tunnelID == id }
    }

    func members(for status: SystemConnectionStatus) async -> [TunnelIdentifier] {
        if case .connected = status, let profiles = try? await request(.activeProfiles) {
            return profiles.map(\.tunnelID)
        }
        if !known.isEmpty, status != .connecting { return known }
        guard let installed = await controller.installedTunnel() else { return [] }
        return [installed]
    }

    private func start(_ tunnel: Tunnel, intent: UUID) async throws(ConnectionFailure) {
        guard pending.withLock({ $0[tunnel.id] == intent }) else { return }
        let status = await controller.currentStatus()
        if !status.isActive {
            if status == .disconnecting { await controller.stop() }
            try await install(tunnel, intent: intent)
            return
        }
        if status == .connecting, await controller.installedTunnel() == tunnel.id { return }
        if status == .connecting || status == .reasserting {
            try await waitForProxy()
        }
        let profiles = try await request(.activeProfiles)
        if profiles.isEmpty {
            await controller.stop()
            try await install(tunnel, intent: intent)
            return
        }
        guard !profiles.contains(where: { $0.tunnelID == tunnel.id }) else { return }
        try checkSelection(of: tunnel, among: profiles)
        try await controller.prepareAdditionalProfile(tunnel)
        guard pending.withLock({ $0[tunnel.id] == intent }) else { return }
        let member = TunnelProviderConfiguration(tunnelID: tunnel.id, routingPolicy: tunnel.routingPolicy)
        _ = try await change(.addProfile(member)) { $0.contains(member) }
        await controller.refreshStatus()
    }

    private func install(_ tunnel: Tunnel, intent: UUID) async throws(ConnectionFailure) {
        try await controller.install(tunnel)
        guard pending.withLock({ $0[tunnel.id] == intent }) else { return }
        remember([tunnel.id])
        try await controller.start()
        if await controller.currentStatus().endsSession {
            try await waitForProxy(starting: true)
        }
    }

    private func waitForProxy(starting: Bool = false) async throws(ConnectionFailure) {
        let updates = controller.statusUpdates()
        let started = await withTaskGroup(of: Bool.self) { group in
            group.addTask {
                for await status in updates {
                    if starting {
                        if status.isActive { return true }
                        continue
                    }
                    if case .connected = status { return true }
                    if !status.isActive { return false }
                }
                return false
            }
            group.addTask {
                try? await Task.sleep(for: .seconds(starting ? 5 : 30))
                return false
            }
            defer { group.cancelAll() }
            return await group.next() ?? false
        }
        guard started else { throw .extensionUnavailable }
    }

    private func checkSelection(
        of tunnel: Tunnel, among profiles: [TunnelProviderConfiguration]
    ) throws(ConnectionFailure) {
        let selection = tunnel.routingPolicy.applicationSelection
        if profiles.contains(where: {
            $0.tunnelID != tunnel.id && selection.conflicts(with: $0.routingPolicy.applicationSelection)
        }) {
            throw .applicationConflict
        }
    }

    private func remove(_ id: TunnelIdentifier) async throws(ConnectionFailure) {
        let status = await controller.currentStatus()
        guard status.isActive else { return }
        if status == .connecting, known == [id] {
            await controller.stop()
            remember([])
            return
        }
        if status == .connecting || status == .reasserting {
            try await waitForProxy()
        }
        let profiles = try await request(.activeProfiles)
        guard profiles.contains(where: { $0.tunnelID == id }) else {
            if profiles.isEmpty { await controller.stop() }
            return
        }
        let updated = try await change(.removeProfile(id)) { profiles in
            !profiles.contains(where: { $0.tunnelID == id })
        }
        if updated.isEmpty {
            await controller.stop()
        } else {
            await controller.refreshStatus()
        }
    }
}

extension ApplicationConnections {
    private func change(
        _ command: ProviderRequest, confirmed: ([TunnelProviderConfiguration]) -> Bool
    ) async throws(ConnectionFailure) -> [TunnelProviderConfiguration] {
        let updated: [TunnelProviderConfiguration]
        do {
            updated = try await request(command)
        } catch .extensionUnavailable {
            await controller.refreshStatus()
            let current = try await request(.activeProfiles)
            guard confirmed(current) else { throw .extensionUnavailable }
            return current
        }
        guard confirmed(updated) else { throw .startRejected }
        return updated
    }

    private func request(
        _ command: ProviderRequest
    ) async throws(ConnectionFailure) -> [TunnelProviderConfiguration] {
        let version = revision
        guard let response = try? await messenger.send(command) else { throw .extensionUnavailable }
        switch response {
        case .profiles(let profiles):
            if command != .activeProfiles || version == revision { remember(profiles.map(\.tunnelID)) }
            return profiles
        case .failure(.applicationConflict): throw .applicationConflict
        case .failure(.configurationRejected): throw .engineFailed(.configurationRejected)
        case .failure(.routingPolicyRejected): throw .routingModeUnsupported
        case .failure(.internalFailure): throw .engineFailed(.internalFailure)
        default: throw .extensionUnavailable
        }
    }

    private func remember(_ identifiers: [TunnelIdentifier]) {
        known = identifiers
        revision += 1
    }
}
