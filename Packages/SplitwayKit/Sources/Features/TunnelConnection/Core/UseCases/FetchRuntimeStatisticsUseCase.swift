import ProviderMessaging
import TunnelEngine
import TunnelLibrary

public struct FetchRuntimeStatisticsUseCase: Sendable {
    private let messenger: any ProviderMessenger

    private let primary: (any SystemTunnelController)?
    private let applications: ApplicationConnections?

    public init(
        messenger: any ProviderMessenger, primary: (any SystemTunnelController)? = nil,
        applications: ApplicationConnections? = nil
    ) {
        self.primary = primary
        self.applications = applications
        self.messenger = messenger
    }

    public func execute(for id: TunnelIdentifier) async throws(RuntimeStatisticsError) -> RuntimeStatistics {
        if let primary, let applications {
            let status = await primary.currentStatus()
            if await primary.installedTunnel() != id || !status.isActive {
                return try await fetch(.profileStatistics(id), from: applications.messenger)
            }
        }
        return try await execute()
    }

    public func execute() async throws(RuntimeStatisticsError) -> RuntimeStatistics {
        try await fetch(.runtimeStatistics, from: messenger)
    }

    private func fetch(
        _ request: ProviderRequest, from messenger: any ProviderMessenger
    ) async throws(RuntimeStatisticsError) -> RuntimeStatistics {
        let response: ProviderResponse
        do {
            response = try await messenger.send(request)
        } catch .incompatibleExtension {
            throw .incompatibleExtension
        } catch {
            throw .extensionUnavailable
        }
        switch response {
        case .runtimeStatistics(let statistics): return statistics
        case .failure(reason: .tunnelNotRunning): throw .tunnelNotRunning
        case .failure(reason: .unsupportedProtocolVersion): throw .incompatibleExtension
        default: throw .unexpectedResponse
        }
    }
}
