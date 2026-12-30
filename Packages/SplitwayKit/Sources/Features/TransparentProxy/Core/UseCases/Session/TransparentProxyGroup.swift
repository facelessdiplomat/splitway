import AppRouting
import PacketTunnel
import ProviderMessaging
import Synchronization
import TunnelEngine
import TunnelLibrary

public final class TransparentProxyGroup: Sendable {
    private struct Entry: Sendable {
        let session: TransparentProxySession
        let configuration: TunnelProviderConfiguration
        let matcher: ApplicationMatcher
        var isActive: Bool

        init(session: TransparentProxySession, configuration: TunnelProviderConfiguration, isActive: Bool) {
            self.session = session
            self.configuration = configuration
            matcher = ApplicationMatcher(configuration.routingPolicy.applicationSelection.applications)
            self.isActive = isActive
        }
    }

    private struct Assignment: Sendable {
        let router: ProxiedFlowRouter
        let source: SourceApplication
        let runtime: ProxiedFlowRouter.ActiveRuntime?
    }

    private let makeSession: @Sendable () -> TransparentProxySession
    private let entries = Mutex<[Entry]>([])

    public init(makeSession: @escaping @Sendable () -> TransparentProxySession) {
        self.makeSession = makeSession
    }

    public var configurations: [TunnelProviderConfiguration] {
        entries.withLock { entries in entries.compactMap { $0.isActive ? $0.configuration : nil } }
    }

    public func add(_ tunnel: ActiveTunnel) async throws(TransparentProxyError) {
        let configuration = TunnelProviderConfiguration(tunnelID: tunnel.id, routingPolicy: tunnel.routingPolicy)
        let session = makeSession()
        try entries.withLock { entries throws(TransparentProxyError) in
            guard !entries.contains(where: { $0.configuration.tunnelID == tunnel.id || $0.session === session }) else {
                throw .routingModeUnsupported
            }
            try Self.validate(configuration, against: entries)
            entries.append(Entry(session: session, configuration: configuration, isActive: false))
        }
        do {
            _ = try await session.start(tunnel)
            try entries.withLock { entries throws(TransparentProxyError) in
                guard !Task.isCancelled, let index = entries.firstIndex(where: { $0.session === session })
                else { throw .notRunning }
                entries[index].isActive = true
            }
        } catch {
            entries.withLock { entries in entries.removeAll { $0.session === session } }
            await session.stop()
            throw error
        }
    }

    public func remove(_ id: TunnelIdentifier) async throws(TransparentProxyError) {
        let session = try entries.withLock { entries throws(TransparentProxyError) -> TransparentProxySession in
            guard let index = entries.firstIndex(where: { $0.configuration.tunnelID == id })
            else { throw .notRunning }
            return entries.remove(at: index).session
        }
        await session.stop()
    }

    public func stop() async {
        let sessions = entries.withLock { entries in
            defer { entries.removeAll() }
            return entries.map(\.session)
        }
        for session in sessions {
            await session.stop()
        }
    }

    public func apply(_ configuration: TunnelProviderConfiguration) throws(TransparentProxyError) {
        try entries.withLock { entries throws(TransparentProxyError) in
            guard
                let index = entries.firstIndex(where: {
                    $0.isActive && $0.configuration.tunnelID == configuration.tunnelID
                })
            else { throw .notRunning }
            try Self.validate(configuration, against: entries)
            let session = entries[index].session
            try session.apply(configuration.routingPolicy)
            entries[index] = Entry(session: session, configuration: configuration, isActive: true)
        }
    }

    public func runtimeStatistics(for id: TunnelIdentifier) throws(TransparentProxyError) -> RuntimeStatistics {
        let session = entries.withLock { entries in
            entries.first(where: { $0.isActive && $0.configuration.tunnelID == id })?.session
        }
        guard let session else { throw .notRunning }
        return try session.runtimeStatistics()
    }

    public func handleStream(_ flow: any ProxiedStreamFlow, request: ProxiedFlowRequest) -> Bool {
        guard let assignment = assignment(for: request) else { return false }
        guard let runtime = assignment.runtime else {
            flow.closeRead(with: .refused)
            flow.closeWrite(with: .refused)
            return true
        }
        return assignment.router.handleStream(flow, request: request, source: assignment.source, in: runtime)
    }

    public func handleDatagrams(_ flow: any ProxiedDatagramFlow, request: ProxiedFlowRequest) -> Bool {
        guard let assignment = assignment(for: request) else { return false }
        guard let runtime = assignment.runtime else {
            flow.closeRead(with: .refused)
            flow.closeWrite(with: .refused)
            return true
        }
        return assignment.router.handleDatagrams(flow, request: request, source: assignment.source, in: runtime)
    }

    private func assignment(for request: ProxiedFlowRequest) -> Assignment? {
        guard let router = entries.withLock({ $0.first?.session.router }) else { return nil }
        let source = router.sourceApplication(for: request)
        return entries.withLock { entries in
            var selected: Entry?
            var depth = Int.max
            for entry in entries {
                guard let match = entry.matcher.matchDepth(of: source), match < depth else { continue }
                selected = entry
                depth = match
                if depth == 0 { break }
            }
            guard let selected else { return nil }
            let runtime = selected.isActive ? selected.session.router.activeRuntime() : nil
            if runtime == nil, selected.configuration.routingPolicy.whenTunnelUnavailable == .bypass { return nil }
            return Assignment(router: selected.session.router, source: source, runtime: runtime)
        }
    }

    private static func validate(_ configuration: TunnelProviderConfiguration, against entries: [Entry])
        throws(TransparentProxyError)
    {
        guard case .selectedApplications(let selection) = configuration.routingPolicy.mode else {
            throw .routingModeUnsupported
        }
        for entry in entries where entry.configuration.tunnelID != configuration.tunnelID {
            if selection.conflicts(with: entry.configuration.routingPolicy.applicationSelection) {
                throw .applicationConflict
            }
        }
    }
}
