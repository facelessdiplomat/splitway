import AppRouting
import Foundation
import PacketTunnel
import ProviderMessaging
import TunnelLibrary

public actor TransparentProxyMessageHandler: ProviderMessageHandler {
    private let group: TransparentProxyGroup
    private let loadActiveTunnel: LoadActiveTunnelUseCase
    private let store: any ProxyProfileStore
    private var activation: TunnelProviderConfiguration?
    private var isChanging = false
    private var profiles: [TunnelProviderConfiguration] = []

    public init(group: TransparentProxyGroup, loadActiveTunnel: LoadActiveTunnelUseCase, store: any ProxyProfileStore) {
        self.group = group
        self.loadActiveTunnel = loadActiveTunnel
        self.store = store
    }

    public func start(configuration: TunnelProviderConfiguration) async throws(TransparentProxyError) {
        guard activation == nil, !isChanging else { throw .routingModeUnsupported }
        guard configuration.routingPolicy.mode.kind == .selectedApplications else { throw .routingModeUnsupported }
        isChanging = true
        defer { isChanging = false }
        activation = configuration
        do {
            let initial = Self.member(configuration)
            let saved = try await store.load(for: Self.storageID(configuration))
            let profiles = saved ?? [initial]
            guard !profiles.isEmpty else { throw TransparentProxyError.notRunning }
            for profile in profiles {
                try await activate(profile)
            }
            if saved == nil { try await persist(group.configurations) }
            guard activation != nil else { throw TransparentProxyError.notRunning }
            self.profiles = group.configurations
        } catch {
            await stop()
            throw error as? TransparentProxyError ?? .engineFailed(.internalFailure)
        }
    }

    public func stop() async {
        activation = nil
        profiles = []
        await group.stop()
    }

    public func handle(_ request: ProviderRequest) async -> ProviderResponse {
        switch request {
        case .healthCheck:
            return .health(isTunnelRunning: !profiles.isEmpty)
        case .activeProfiles:
            return .profiles(profiles)
        case .profileStatistics(let id):
            return statistics(for: id)
        case .runtimeStatistics:
            guard profiles.count == 1, let current = profiles.first else { return .failure(reason: .tunnelNotRunning) }
            return statistics(for: current.tunnelID)
        case .applyRoutingPolicy, .addProfile, .removeProfile, .updateProfile:
            guard activation != nil, !profiles.isEmpty else { return .failure(reason: .tunnelNotRunning) }
            guard !isChanging else { return .failure(reason: .routingPolicyRejected) }
            isChanging = true
            defer { isChanging = false }
            return await change(request, current: profiles)
        }
    }

    private func change(_ request: ProviderRequest, current: [TunnelProviderConfiguration]) async -> ProviderResponse {
        do {
            switch request {
            case .addProfile(let configuration):
                guard activation?.activationID != nil else { return .failure(reason: .routingPolicyRejected) }
                try await add(Self.member(configuration))
            case .removeProfile(let id):
                try await remove(id, from: current)
            case .updateProfile(let configuration):
                try await update(Self.member(configuration), in: current)
            case .applyRoutingPolicy(let policy):
                guard current.count == 1, let only = current.first else {
                    return .failure(reason: .routingPolicyRejected)
                }
                try await update(
                    TunnelProviderConfiguration(tunnelID: only.tunnelID, routingPolicy: policy), in: current)
            default:
                return .failure(reason: .malformedRequest)
            }
            return commitChange(for: request)
        } catch {
            return .failure(reason: Self.failure(for: error))
        }
    }

    private func commitChange(for request: ProviderRequest) -> ProviderResponse {
        guard activation != nil else { return .failure(reason: .tunnelNotRunning) }
        profiles = group.configurations
        if case .applyRoutingPolicy = request { return .routingPolicyApplied }
        return .profiles(profiles)
    }

    private func activate(_ configuration: TunnelProviderConfiguration) async throws(TransparentProxyError) {
        guard configuration.routingPolicy.mode.kind == .selectedApplications else { throw .routingModeUnsupported }
        guard let tunnel = try? await loadActiveTunnel.execute(configuration: configuration) else {
            throw .engineFailed(.configurationRejected)
        }
        guard activation != nil, !Task.isCancelled else { throw .notRunning }
        try await group.add(tunnel)
    }

    private func add(_ configuration: TunnelProviderConfiguration) async throws(TransparentProxyError) {
        try await activate(configuration)
        do {
            try await persist(group.configurations)
        } catch {
            try? await group.remove(configuration.tunnelID)
            throw error
        }
    }

    private func remove(
        _ id: TunnelIdentifier,
        from current: [TunnelProviderConfiguration]
    ) async throws(TransparentProxyError) {
        let remaining = current.filter { $0.tunnelID != id }
        guard remaining.count != current.count else { throw .notRunning }
        try await persist(remaining)
        do {
            try await group.remove(id)
        } catch {
            try? await persist(current)
            throw error
        }
    }

    private func update(
        _ configuration: TunnelProviderConfiguration,
        in current: [TunnelProviderConfiguration]
    ) async throws(TransparentProxyError) {
        guard let previous = current.first(where: { $0.tunnelID == configuration.tunnelID }) else { throw .notRunning }
        try group.apply(configuration)
        do {
            try await persist(group.configurations)
        } catch {
            try? group.apply(previous)
            throw error
        }
    }

    private func persist(_ profiles: [TunnelProviderConfiguration]) async throws(TransparentProxyError) {
        guard let activation else { throw .notRunning }
        do {
            try await store.save(profiles, for: Self.storageID(activation))
        } catch {
            throw .engineFailed(.internalFailure)
        }
    }

    private func statistics(for id: TunnelIdentifier) -> ProviderResponse {
        guard profiles.contains(where: { $0.tunnelID == id }) else { return .failure(reason: .tunnelNotRunning) }
        do {
            return .runtimeStatistics(statistics: try group.runtimeStatistics(for: id))
        } catch {
            return .failure(reason: Self.failure(for: error))
        }
    }

    private static func storageID(_ configuration: TunnelProviderConfiguration) -> UUID {
        configuration.activationID ?? configuration.tunnelID.rawValue
    }

    private static func member(_ configuration: TunnelProviderConfiguration) -> TunnelProviderConfiguration {
        TunnelProviderConfiguration(tunnelID: configuration.tunnelID, routingPolicy: configuration.routingPolicy)
    }

    private static func failure(for error: TransparentProxyError) -> ProviderFailure {
        switch error {
        case .notRunning: .tunnelNotRunning
        case .routingModeUnsupported: .routingPolicyRejected
        case .applicationConflict: .applicationConflict
        case .engineFailed(.configurationRejected), .invalidInterface: .configurationRejected
        case .engineFailed, .endpointUnresolvable: .internalFailure
        }
    }
}
