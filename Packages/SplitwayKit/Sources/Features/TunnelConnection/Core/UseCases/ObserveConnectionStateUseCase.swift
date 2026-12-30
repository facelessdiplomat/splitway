public struct ObserveConnectionStateUseCase: Sendable {
    private let controller: any SystemTunnelController
    private let applications: ApplicationConnections?

    public init(controller: any SystemTunnelController, applications: ApplicationConnections? = nil) {
        self.controller = controller
        self.applications = applications
    }

    public func execute() -> AsyncStream<SlotState> {
        let primary = states(controller, profiles: nil)
        guard let applications else { return primary }
        let proxy = states(applications.controller, profiles: applications)
        return AsyncStream { continuation in
            let combined = CombinedStates(continuation)
            let observation = Task {
                await withDiscardingTaskGroup { group in
                    group.addTask {
                        for await value in primary { await combined.update(primary: value) }
                    }
                    group.addTask {
                        for await value in proxy { await combined.update(proxy: value) }
                    }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in observation.cancel() }
        }
    }

    private func states(
        _ slot: any SystemTunnelController, profiles: ApplicationConnections?
    ) -> AsyncStream<SlotState> {
        AsyncStream { continuation in
            let observation = Task {
                var stateMachine = ConnectionStateMachine()
                for await status in slot.statusUpdates() {
                    let reason =
                        stateMachine.needsDisconnectReason(for: status)
                        ? await slot.lastDisconnectFailure()
                        : nil
                    let connection = stateMachine.apply(status, disconnectReason: reason)
                    if let profiles {
                        let members = await profiles.members(for: status)
                        continuation.yield(SlotState(members: members, connection: connection))
                    } else {
                        continuation.yield(SlotState(tunnelID: await slot.installedTunnel(), connection: connection))
                    }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in observation.cancel() }
        }
    }
}

private actor CombinedStates {
    private let continuation: AsyncStream<SlotState>.Continuation
    private var primary: SlotState?
    private var proxy: SlotState?

    init(_ continuation: AsyncStream<SlotState>.Continuation) {
        self.continuation = continuation
    }

    func update(primary: SlotState? = nil, proxy: SlotState? = nil) {
        if let primary { self.primary = primary }
        if let proxy { self.proxy = proxy }
        if let primary = self.primary, let proxy = self.proxy {
            continuation.yield(primary.combining(applications: proxy))
        }
    }
}
