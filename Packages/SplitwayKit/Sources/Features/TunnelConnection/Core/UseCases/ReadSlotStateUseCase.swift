public struct ReadSlotStateUseCase: Sendable {
    private let controller: any SystemTunnelController
    private let applications: ApplicationConnections?

    public init(controller: any SystemTunnelController, applications: ApplicationConnections? = nil) {
        self.controller = controller
        self.applications = applications
    }

    public func execute() async -> SlotState {
        var stateMachine = ConnectionStateMachine()
        let connection = stateMachine.apply(await controller.currentStatus(), disconnectReason: nil)
        let primary = SlotState(tunnelID: await controller.installedTunnel(), connection: connection)
        guard let applications else { return primary }
        let status = await applications.controller.currentStatus()
        var proxyMachine = ConnectionStateMachine()
        let proxy = SlotState(
            members: await applications.members(for: status),
            connection: proxyMachine.apply(status, disconnectReason: nil))
        return primary.combining(applications: proxy)
    }
}
