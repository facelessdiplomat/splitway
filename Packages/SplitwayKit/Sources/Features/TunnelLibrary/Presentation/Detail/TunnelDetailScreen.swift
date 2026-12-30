import SwiftUI
import TunnelLibrary

struct TunnelDetailScreen: View {
    private let row: TunnelRow
    private let primaryName: String?
    private let toggleConnection: @MainActor () -> Void
    @State private var model: TunnelDetailModel

    init(
        tunnel: Tunnel,
        row: TunnelRow,
        primaryName: String?,
        statistics: TunnelStatisticsPolling,
        toggleConnection: @escaping @MainActor () -> Void
    ) {
        self.row = row
        self.primaryName = primaryName
        self.toggleConnection = toggleConnection
        _model = State(initialValue: TunnelDetailModel(tunnel: tunnel, polling: statistics))
    }

    var body: some View {
        TunnelDetailView(
            row: row,
            primaryName: primaryName,
            model: model,
            toggleConnection: toggleConnection
        )
        .task(id: row.status.reportsStatistics) {
            await model.trackStatistics(isTunnelRunning: row.status.reportsStatistics)
        }
    }
}
