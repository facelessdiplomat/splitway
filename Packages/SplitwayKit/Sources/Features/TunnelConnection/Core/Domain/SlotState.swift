import TunnelLibrary

public struct SlotState: Sendable, Hashable {
    public static let empty = SlotState(tunnelID: nil, connection: .disconnected)

    public let tunnelID: TunnelIdentifier?
    public let connection: ConnectionState
    private let additionalConnections: [TunnelIdentifier: ConnectionState]

    public init(
        tunnelID: TunnelIdentifier?, connection: ConnectionState,
        additionalConnections: [TunnelIdentifier: ConnectionState] = [:]
    ) {
        self.tunnelID = tunnelID
        self.connection = connection
        self.additionalConnections = additionalConnections
    }

    public func connectionState(of tunnel: TunnelIdentifier) -> ConnectionState {
        tunnelID == tunnel ? connection : additionalConnections[tunnel] ?? .disconnected
    }

    init(members: [TunnelIdentifier], connection: ConnectionState) {
        self.init(
            tunnelID: members.first, connection: connection,
            additionalConnections: Dictionary(
                members.dropFirst().map { ($0, connection) }, uniquingKeysWith: { first, _ in first }))
    }

    func combining(applications: SlotState) -> SlotState {
        guard let id = tunnelID else { return applications }
        guard let appID = applications.tunnelID else { return self }
        var states = applications.additionalConnections
        states[appID] = applications.connection
        if !connection.isActive, applications.connection.isActive {
            if states[id] == nil { states[id] = connection }
            states[appID] = nil
            return SlotState(tunnelID: appID, connection: applications.connection, additionalConnections: states)
        }
        states[id] = nil
        return SlotState(tunnelID: id, connection: connection, additionalConnections: states)
    }
}
