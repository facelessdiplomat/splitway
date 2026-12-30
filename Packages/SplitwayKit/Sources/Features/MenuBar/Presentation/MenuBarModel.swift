import MenuBar
import Observation
import TunnelLibraryPresentation

@MainActor
@Observable
public final class MenuBarModel {
    public private(set) var isMainWindowRequested = false

    private let tunnels: TunnelListModel
    private let quitConfirmation: any QuitConfirmation
    private let lifecycle: any ApplicationLifecycle

    public init(tunnels: TunnelListModel, quitConfirmation: any QuitConfirmation, lifecycle: any ApplicationLifecycle) {
        self.tunnels = tunnels
        self.quitConfirmation = quitConfirmation
        self.lifecycle = lifecycle
    }

    public var icon: MenuBarIcon {
        MenuBarIcon(statuses: tunnels.rows.map(\.status))
    }

    public var items: [MenuBarTunnel] {
        tunnels.rows.map(MenuBarTunnel.init(row:))
    }

    public var activeTunnels: [TunnelRow] {
        tunnels.rows.filter(\.isConnectionActive)
    }

    public var activeTunnel: TunnelRow? {
        tunnels.activePrimary ?? activeTunnels.first
    }

    public var headlineTunnel: TunnelRow? {
        activeTunnel ?? tunnels.rows.first { row in row.status.failure != nil || row.status == .disconnecting }
    }

    public var hasNoTunnels: Bool {
        tunnels.isEmpty
    }

    public func start() async {
        await tunnels.load()
        await tunnels.observeConnection()
    }

    public func select(_ tunnel: MenuBarTunnel) async {
        guard let row = tunnels.row(withID: tunnel.id) else { return }
        await tunnels.toggleConnection(of: row)
        if tunnels.tunnelAwaitingSystemPrompt == row.id || tunnels.alert != nil {
            requestMainWindow()
        }
    }

    public func requestMainWindow() {
        isMainWindowRequested = true
        lifecycle.activate()
    }

    public func mainWindowShown() {
        isMainWindowRequested = false
    }

    public func quit() async {
        let names = activeTunnels.map(\.name)
        guard !names.isEmpty else {
            lifecycle.terminate()
            return
        }
        switch await quitConfirmation.decision(forActiveTunnelsNamed: names) {
        case .disconnectAndQuit:
            await tunnels.disconnectAll()
            lifecycle.terminate()
        case .quitKeepingConnection:
            lifecycle.terminate()
        case .stay:
            break
        }
    }
}
